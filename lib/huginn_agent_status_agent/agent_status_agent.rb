module Agents
  class AgentStatusAgent < Agent
    include FormConfigurable

    can_dry_run!
    no_bulk_receive!
    default_schedule 'every_5m'

    description do
      <<-MD
        The Agent Status Agent monitors other agents and creates an event for each agent that is currently **not working**.

        An agent is considered not working when its own `working?` method returns false.
        This typically means either:
        - It has recent error logs, or
        - It has exceeded its `expected_update_period_in_days` or `expected_receive_period_in_days`.

        This matches the “Working: Yes/No” indicator shown in the Huginn UI.

        Options:
        - `changes_only` – when true, only emit events for agents that newly became not working (default false, recommended for continuous monitoring).
        - `debug` – log extra information.
        - `expected_receive_period_in_days` – used only for this agent’s own working status.

        Connect this agent to a LiquidOutputAgent (Last X events mode) for external monitoring (e.g. Icinga).
      MD
    end

    event_description <<-MD
      One event is created per currently non-working agent. Payload looks like:

      {
        "id": 46,
        "name": "My Website Agent",
        "type": "Agents::WebsiteAgent",
        "schedule": "every_12h",
        "last_event_at": "...",
        "last_error_log_at": "...",
        "reason": "recent error logs"
      }
    MD

    def default_options
      {
        'changes_only' => 'false',
        'debug' => 'false',
        'expected_receive_period_in_days' => '2'
      }
    end

    form_configurable :changes_only, type: :boolean
    form_configurable :debug, type: :boolean
    form_configurable :expected_receive_period_in_days, type: :string

    def validate_options
      if options.key?('changes_only') && boolify(options['changes_only']).nil?
        errors.add(:base, "if provided, changes_only must be true or false")
      end

      if options.key?('debug') && boolify(options['debug']).nil?
        errors.add(:base, "if provided, debug must be true or false")
      end

      unless options['expected_receive_period_in_days'].present? && options['expected_receive_period_in_days'].to_i > 0
        errors.add(:base, "Please provide a positive 'expected_receive_period_in_days'")
      end
    end

    def working?
      event_created_within?(interpolated['expected_receive_period_in_days']) && !recent_error_logs?
    end

    def check
      check_status
    end

    private

    def check_status
      candidates = user.agents.where(disabled: false).where.not(id: id)
      failing = candidates.select { |agent| !agent_working?(agent) }

      log "Found #{failing.size} non-working agent(s)" if boolify(interpolated['debug'])

      payloads = failing.map { |agent| build_payload(agent) }

      if boolify(interpolated['changes_only'])
        emit_changes_only(payloads)
      else
        payloads.each { |payload| create_event(payload: payload) }
        memory['last_failing_ids'] = failing.map(&:id).sort
      end
    end

    def agent_working?(agent)
      agent.working?
    rescue StandardError => e
      log "Error calling working? on agent #{agent.id} (#{agent.name}): #{e.message}"
      false
    end

    def build_payload(agent)
      {
        'id' => agent.id,
        'name' => agent.name,
        'type' => agent.type,
        'schedule' => agent.schedule,
        'last_event_at' => agent.last_event_at&.iso8601,
        'last_check_at' => agent.last_check_at&.iso8601,
        'last_receive_at' => agent.last_receive_at&.iso8601,
        'last_error_log_at' => agent.last_error_log_at&.iso8601,
        'reason' => determine_reason(agent)
      }
    end

    def determine_reason(agent)
      if agent.recent_error_logs?
        'recent error logs'
      elsif !agent.event_created_within?(extract_period(agent))
        'exceeded expected period'
      else
        'not working'
      end
    end

    def extract_period(agent)
      opts = agent.options || {}
      (opts['expected_update_period_in_days'] || opts['expected_receive_period_in_days'] || 2).to_i
    end

    def emit_changes_only(payloads)
      previous_ids = Array(memory['last_failing_ids']).map(&:to_i)
      current_ids = payloads.map { |p| p['id'] }

      new_failures = payloads.select { |p| !previous_ids.include?(p['id']) }
      new_failures.each { |payload| create_event(payload: payload) }

      if boolify(interpolated['debug'])
        log "changes_only: #{new_failures.size} new failure(s)"
      end

      memory['last_failing_ids'] = current_ids.sort
    end
  end
end
