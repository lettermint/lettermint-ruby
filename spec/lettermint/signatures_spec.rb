# frozen_string_literal: true

require "rbs"

RSpec.describe "The signatures in sig/" do
  loader = RBS::EnvironmentLoader.new
  loader.add(path: Pathname(File.expand_path("../../sig", __dir__)))
  builder = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(loader).resolve_type_names)

  # Public in Ruby only because other parts of the SDK or ActiveSupport call it.
  internal = %i[as_json]
  private_api = [Lettermint::Secret, Lettermint::Config, Lettermint::ConnectionPool, Lettermint::Transport,
                 Lettermint::Operation, Lettermint::MailMessage]
  kinds = { req: :required_positionals, opt: :optional_positionals, key: :optional_keywords }

  [Lettermint, Lettermint::Resources, Lettermint::Types].each do |scope|
    (scope.constants.map { |name| scope.const_get(name) }.grep(Class) - private_api).each do |type|
      it "match #{type}" do
        signatures = builder.build_instance(RBS::TypeName.parse("::#{type.name}")).methods
        own = signatures.select { |_, method| method.defined_in.to_s == "::#{type.name}" && method.public? }
        expect(type.public_instance_methods(false) - internal - signatures.keys).to be_empty
        expect(own.keys - type.public_instance_methods).to be_empty

        own.slice(*type.public_instance_methods(false)).each do |name, method|
          function = method.method_types.first.type
          type.instance_method(name).parameters.group_by(&:first).slice(*kinds.keys).each do |kind, parameters|
            declared = function.public_send(kinds[kind])
            declared = declared.is_a?(Hash) ? declared.keys : declared.map(&:name)
            expect(declared).to include(*parameters.map(&:last)), "#{type}##{name}"
          end
        end
      end
    end
  end
end
