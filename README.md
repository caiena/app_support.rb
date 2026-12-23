# AppSupport

Bibliotecas de apoio para aplicações Rails: quatro gems, que podem ser usadas juntas ou separadas, e a `app_support`,
que só reúne as quatro.

| Gem | Módulo | Para quê | Depende de |
|---|---|---|---|
| [params](params/README.md) | `Params` | declarar, converter e validar parâmetros | `activemodel` e `bigdecimal` |
| [actions](actions/README.md) | `Actions` | operações de negócio, uma classe por operação | `activemodel` e `params` |
| [models](models/README.md) | `Models` | models sem banco de dados | `activemodel` |
| [abilities](abilities/README.md) | `Abilities` | papéis e controle de acesso | só `activesupport` |

As quatro dependem de `activesupport`. Aceitam Ruby 3.3 ou maior e Rails 8.

**Nenhuma conhece a aplicação que a usa**, e só a Actions conhece outra gem daqui. Uma aplicação deve citá-las nas suas
classes base, como `ApplicationAction` e `ApplicationAbility`, e usar essas classes no resto do código.

## Uso

```ruby
# Gemfile
git "https://github.com/caiena/app_support.rb", tag: "v0.1.0" do
  gem "actions"
  gem "params"
end
```

O Gemfile lista só o que a aplicação usa. Para usar todas, basta a `app_support`:

```ruby
gem "app_support", git: "https://github.com/caiena/app_support.rb", tag: "v0.1.0"
```

**Todas as gems daqui precisam vir de um só bloco `git`.** No rubygems.org, `params`, `actions`, `models` e
`abilities` são gems de outras pessoas, e o Bundler só escolhe as nossas porque o bloco é a origem de todas:

- **Uma linha `gem "abilities"` fora do bloco pode instalar a pública, sem nenhum aviso.** O Bundler só para com um erro
  em alguns casos, como quando o bloco também lista a mesma gem.
- **Uma versão exata não protege:** o rubygems.org também tem uma `actions` e uma `abilities` `0.1.0`.

**Para conferir, veja o `Gemfile.lock`:** as nossas ficam em `GIT`, nunca em `GEM`. É bom que a aplicação tenha um teste
que falhe se uma delas vier de outro lugar: `Gem.loaded_specs["params"].source` precisa ser um `Bundler::Source::Git`. Se
a aplicação nem iniciar, com um erro como `uninitialized constant Params`, a causa pode ser a mesma.

## Carga

O Bundler carrega as gems no boot, e cada uma carrega todos os seus arquivos de uma vez, com `require_relative`. Por
isso:

- **Depois de alterar uma gem, reinicie o servidor, o Sidekiq e o console.** Elas não são recarregadas em
  desenvolvimento. As classes da aplicação que as usam continuam sendo.
- **Um arquivo novo precisa de um `require_relative` em `lib/<nome>.rb`**, depois dos que ele usa na carga, como a sua
  classe pai. Um teste da `app_support` falha se faltar algum.
- **Os outros arquivos de uma gem não têm requires.** Os de outras bibliotecas também ficam em `lib/<nome>.rb`.
- **O arquivo segue o nome da constante**: `Params::Types::Date` fica em `params/lib/params/types/date.rb`.

## Testes

```bash
bundle install
bin/test                 # todas as gems, cada uma em um processo
bin/test params actions  # só estas
bundle exec rubocop
```

- As suítes usam só o Minitest, sem o Rails. O que depende dele, como registros de verdade, é testado nas aplicações.
- O `standalone_test.rb` de cada gem a carrega em outro processo, só com as suas dependências. O teste da `app_support`
  confere que ela carrega as quatro.

### Em outras versões

O arquivo `Appraisals` lista as versões do Rails, e o [Appraisal](https://github.com/thoughtbot/appraisal) cria um
Gemfile para cada uma, em `gemfiles/`:

```bash
bundle exec appraisal install             # instala as dependências de todas
bundle exec appraisal bin/test            # testa em todas
bundle exec appraisal rails-8.1 bin/test  # só em uma
```

Depois de alterar o `Appraisals` ou o `Gemfile`, rode `bundle exec appraisal generate` e inclua `gemfiles/` no commit.

O Appraisal não escolhe a versão do Ruby. No GitHub, a CI combina cada Ruby com cada Rails. Localmente, com o asdf,
defina `ASDF_RUBY_VERSION` antes dos mesmos comandos:

```bash
export ASDF_RUBY_VERSION=3.3.14
bundle install && bundle exec appraisal install && bundle exec appraisal bin/test
```

## Versões

As cinco têm sempre a mesma versão, a do arquivo `VERSION`. A `actions` depende da `params`, e a `app_support` das
outras quatro, exatamente nessa versão. Para mudá-la:

1. Altere `VERSION`.
2. Descreva a mudança no `CHANGELOG.md` de cada gem que mudou. As outras sobem de versão sem uma entrada.
3. Rode `bundle lock --local`, que atualiza o `Gemfile.lock`.
4. Depois do commit, crie a tag com o mesmo número, como `v0.1.0`. Ela vale para as cinco.

O `allowed_push_host` dos gemspecs é vazio de propósito: impede que sejam publicadas por engano.

## Licença

[MIT](LICENSE).
