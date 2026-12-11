# AgentStatusAgent

Huginn agent that emits one event for each agent that is currently not working.

An agent is not working when its own `working?` method returns false. That matches the Working indicator in the Huginn UI: recent error logs, or an exceeded `expected_update_period_in_days` / `expected_receive_period_in_days`. The check uses ActiveRecord and works on PostgreSQL and MySQL.

## Installation

This gem is run as part of the [Huginn](https://github.com/huginn/huginn) project. If you haven't already, follow the [Getting Started](https://github.com/huginn/huginn#getting-started) instructions there.

Add this string to your Huginn's .env `ADDITIONAL_GEMS` configuration:

```ruby
huginn_agent_status_agent
# when only using this agent gem it should look like this:
ADDITIONAL_GEMS=huginn_agent_status_agent
```

And then execute:

    $ bundle

## Usage

On each `check`, the agent emits one event per currently non-working agent. Disabled agents and the Agent Status Agent itself are skipped.

Payload keys include `name` and `type`, so a downstream LiquidOutputAgent in Last X events mode can count failures with `events.size` and list `name` / `type`.

Options:

- `changes_only` — when `true`, emit only agents that newly became not working. Leave this `false` for continuous monitoring (Icinga).
- `debug` — log how many non-working agents were found.
- `expected_receive_period_in_days` — used only for this agent's own working status.

For Icinga, set `changes_only` to `false`, keep this agent's events for a short window (1–6 hours), and point a LiquidOutputAgent at Last X events with an `event_limit` larger than the expected number of failing agents (or a window such as `30 minutes`).

## Development

Running `rake` will clone and set up Huginn in `spec/huginn` to run the specs of the Gem in Huginn as if they would be build-in Agents. The desired Huginn repository and branch can be modified in the `Rakefile`:

```ruby
HuginnAgent.load_tasks(branch: '<your branch>', remote: 'https://github.com/<github user>/huginn.git')
```

Make sure to delete the `spec/huginn` directory and re-run `rake` after changing the `remote` to update the Huginn source code.

After the setup is done `rake spec` will only run the tests, without cloning the Huginn source again.

To install this gem onto your local machine, run `bundle exec rake install`. To release a new version, update the version number in `version.rb`, and then run `bundle exec rake release` to create a git tag for the version, push git commits and tags, and push the `.gem` file to [rubygems.org](https://rubygems.org).

## Contributing

1. Fork it ( https://github.com/[my-github-username]/huginn_agent_status_agent/fork )
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create a new Pull Request
