# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "app_support"
  spec.version = File.read(File.expand_path("VERSION", __dir__)).strip
  spec.summary = "As bibliotecas de apoio para aplicações Rails: Abilities, Actions, Models e Params"
  spec.authors = ["Caiena"]
  spec.homepage = "https://github.com/caiena/app_support.rb"
  spec.license = "MIT"

  # Sem o `git ls-files` de costume, para não depender do git nem de um repositório
  spec.files = Dir.glob(["lib/**/*.rb", "*.md", "LICENSE"], base: __dir__)

  spec.required_ruby_version = ">= 3.3"
  spec.metadata = {
    # XXX: vazio, para que `gem push` recuse qualquer servidor. A gem só é distribuída pelo GitHub (@see README.md).
    "allowed_push_host" => "",
    "rubygems_mfa_required" => "true",
  }

  # XXX: a versão exata, porque as cinco têm sempre a mesma (@see README.md)
  %w[abilities actions models params].each { |name| spec.add_dependency name, "= #{spec.version}" }
end
