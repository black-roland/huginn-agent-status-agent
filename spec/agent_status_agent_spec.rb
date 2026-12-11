require 'rails_helper'
require 'huginn_agent/spec_helper'

describe Agents::AgentStatusAgent do
  before do
    @valid_options = Agents::AgentStatusAgent.new.default_options
    @checker = Agents::AgentStatusAgent.new(name: 'AgentStatusAgent', options: @valid_options)
    @checker.user = users(:bob)
    @checker.save!
  end

  describe 'validation' do
    it 'is valid with the default options' do
      expect(@checker).to be_valid
    end

    it 'requires a positive expected_receive_period_in_days' do
      @checker.options['expected_receive_period_in_days'] = '0'
      expect(@checker).not_to be_valid

      @checker.options['expected_receive_period_in_days'] = ''
      expect(@checker).not_to be_valid
    end

    it 'requires boolean changes_only and debug values' do
      @checker.options['changes_only'] = 'sometimes'
      expect(@checker).not_to be_valid

      @checker.options['changes_only'] = 'false'
      @checker.options['debug'] = 'sometimes'
      expect(@checker).not_to be_valid
    end
  end

  describe '#working?' do
    it 'is not working until it has created an event inside the expected period' do
      expect(@checker).not_to be_working

      @checker.create_event(payload: { 'name' => 'probe', 'type' => 'Agents::WebsiteAgent' })
      expect(@checker.reload).to be_working
    end

    it 'is not working when it has recent error logs' do
      @checker.create_event(payload: { 'name' => 'probe', 'type' => 'Agents::WebsiteAgent' })
      @checker.update_columns(last_error_log_at: @checker.reload.last_event_at)
      expect(@checker.reload).not_to be_working
    end
  end

  describe '#check' do
    let(:failing) { create_website('Failing Website', last_event_at: 10.days.ago, last_error_log_at: nil) }
    let(:working) { create_website('Working Website', last_event_at: 1.hour.ago, last_error_log_at: nil) }
    let(:errored) do
      create_website('Errored Website', last_event_at: 1.hour.ago, last_error_log_at: Time.now)
    end
    let(:disabled) do
      agent = create_website('Disabled Website', last_event_at: 10.days.ago, last_error_log_at: nil)
      agent.update_columns(disabled: true)
      agent
    end

    def create_website(name, attrs)
      agent = Agents::WebsiteAgent.new(
        name: name,
        user: users(:bob),
        schedule: 'every_1h',
        options: Agents::WebsiteAgent.new.default_options
      )
      agent.save!
      agent.update_columns(attrs)
      agent.reload
    end

    def scope_to(*agents)
      allow(@checker.user).to receive(:agents).and_return(Agent.where(id: agents.map(&:id)))
    end

    it 'emits one event per currently non-working agent with name and type' do
      scope_to(failing, working, errored, disabled, @checker)

      expect { @checker.check }.to change { @checker.events.count }.by(2)

      payloads = @checker.events.map(&:payload)
      names = payloads.map { |payload| payload['name'] }
      expect(names).to contain_exactly('Failing Website', 'Errored Website')

      failing_payload = payloads.find { |payload| payload['name'] == 'Failing Website' }
      expect(failing_payload['type']).to eq('Agents::WebsiteAgent')
      expect(failing_payload['id']).to eq(failing.id)
      expect(failing_payload['schedule']).to eq('every_1h')
      expect(failing_payload['reason']).to eq('exceeded expected period')
      expect(failing_payload['last_event_at']).to be_present

      errored_payload = payloads.find { |payload| payload['name'] == 'Errored Website' }
      expect(errored_payload['reason']).to eq('recent error logs')
      expect(@checker.memory['last_failing_ids']).to eq([failing.id, errored.id].sort)
    end

    it 'treats an exception from working? as not working' do
      scope_to(working)
      allow_any_instance_of(Agents::WebsiteAgent).to receive(:working?).and_raise(StandardError, 'boom')

      expect { @checker.check }.to change { @checker.events.count }.by(1)
      payload = @checker.events.reorder('id desc').first.payload
      expect(payload['name']).to eq('Working Website')
      expect(payload['reason']).to eq('not working')
      expect(@checker.logs.reorder('id desc').first.message).to include('boom')
    end

    it 'ignores other users, disabled agents, and itself' do
      bob_failing = create_website('Bob Only Failure', last_event_at: 10.days.ago, last_error_log_at: nil)
      disabled_agent = create_website('Bob Disabled Failure', last_event_at: 10.days.ago, last_error_log_at: nil)
      disabled_agent.update_columns(disabled: true)
      jane_failing = Agents::WebsiteAgent.new(
        name: 'Jane Failure',
        user: users(:jane),
        schedule: 'every_1h',
        options: Agents::WebsiteAgent.new.default_options
      )
      jane_failing.save!
      jane_failing.update_columns(last_event_at: 10.days.ago, last_error_log_at: nil)

      @checker.check

      names = @checker.events.map { |event| event.payload['name'] }
      expect(names).to include('Bob Only Failure')
      expect(names).not_to include('Bob Disabled Failure', 'Jane Failure', @checker.name)
      expect(@checker.events.map { |event| event.payload['id'] }).to include(bob_failing.id)
      expect(@checker.events.map { |event| event.payload['id'] }).not_to include(disabled_agent.id, jane_failing.id, @checker.id)
    end

    it 'emits only newly failing agents when changes_only is true' do
      @checker.options['changes_only'] = 'true'
      @checker.save!
      scope_to(failing, working)

      expect { @checker.check }.to change { @checker.events.count }.by(1)
      expect(@checker.events.last.payload['id']).to eq(failing.id)

      expect { @checker.check }.not_to change { @checker.events.count }

      working.update_columns(last_event_at: 30.days.ago)
      expect { @checker.check }.to change { @checker.events.count }.by(1)
      expect(@checker.events.reorder('id desc').first.payload['id']).to eq(working.id)
      expect(@checker.memory['last_failing_ids']).to eq([failing.id, working.id].sort)
    end

    it 'does not emit when a previously failing agent recovers and changes_only is true' do
      @checker.options['changes_only'] = 'true'
      @checker.save!
      scope_to(failing)

      @checker.check
      failing.update_columns(last_event_at: 1.hour.ago)

      expect { @checker.check }.not_to change { @checker.events.count }
      expect(@checker.memory['last_failing_ids']).to eq([])
    end
  end
end
