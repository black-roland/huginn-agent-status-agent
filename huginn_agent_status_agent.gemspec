# coding: utf-8
lib = File.expand_path('../lib', __FILE__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)

Gem::Specification.new do |spec|
  spec.name          = "huginn_agent_status_agent"
  spec.version       = '0.1.11'
  spec.authors       = ["Nicolas Germain"]
  spec.email         = ["ngermain@hihouhou.com"]

  spec.summary       = %q{Huginn agent that emits an event for each agent that is not working.}
  spec.description   = %q{Monitors Huginn agents with each agent's working? method and emits one event per non-working agent. Database-agnostic.}

  spec.homepage      = "https://github.com/hihouhou/huginn_agent_status_agent"

  spec.license       = "MIT"


  spec.files         = Dir['LICENSE.txt', 'lib/**/*']
  spec.executables   = spec.files.grep(%r{^bin/}) { |f| File.basename(f) }
  spec.test_files    = Dir['spec/**/*.rb'].reject { |f| f[%r{^spec/huginn}] }
  spec.require_paths = ["lib"]

  spec.add_development_dependency "bundler", ">= 2.1.0"
  spec.add_development_dependency "rake", "~> 12.3.3"

  spec.add_runtime_dependency "huginn_agent"
end
