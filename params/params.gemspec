# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "params"
  spec.version = File.read(File.expand_path("../VERSION", __dir__)).strip
  spec.summary = "Declaração, conversão e validação de parâmetros sobre o ActiveModel"
  spec.authors = ["Caiena"]
  spec.homepage = "https://github.com/caiena/app_support.rb"
  spec.license = "MIT"

  # Sem o `git ls-files` de costume, para não depender do git nem de um repositório
  spec.files = Dir.glob(["lib/**/*.rb", "doc/**/*.md", "*.md"], base: __dir__)

  spec.required_ruby_version = ">= 3.3"
  spec.metadata = {
    # XXX: vazio, para que `gem push` recuse qualquer servidor. A gem só é distribuída pelo GitHub (@see ../README.md).
    "allowed_push_host" => "",
    "rubygems_mfa_required" => "true",
  }

  spec.add_dependency "activemodel", ">= 8.0", "< 9"
  spec.add_dependency "activesupport", ">= 8.0", "< 9"
  spec.add_dependency "bigdecimal", ">= 3.1", "< 5"
  spec.add_dependency "zeitwerk", ">= 2.6.9", "< 3"
end
