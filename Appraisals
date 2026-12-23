# frozen_string_literal: true

# As versões do Rails em que as gems são testadas. Depois de alterar este arquivo: `bundle exec appraisal generate`
#
# XXX: o Appraisal não escolhe a versão do Ruby, que é a de quem o executa. A matriz completa está em
# .github/workflows/ci.yml.

appraise "rails-8.0" do
  gem "activemodel", "~> 8.0.0"
  gem "activesupport", "~> 8.0.0"
  # XXX: o ActiveSupport 8.0 usa a opção `quirks_mode`, que o json 3 recusa: todo `to_json` levantaria ArgumentError
  gem "json", "~> 2.0"
end

appraise "rails-8.1" do
  gem "activemodel", "~> 8.1.0"
  gem "activesupport", "~> 8.1.0"
end
