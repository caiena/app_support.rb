# Abilities

Biblioteca de controle de acesso: papéis com regras, e a união dos papéis de quem faz uma requisição.

- **Um papel (`Role`)** diz o que pode ser feito e em quais recursos.
- **Uma ability** junta os papéis de um ator. Basta um deles permitir.
- **As audiências** dizem que parte de um recurso o ator alcança: só o que é público, o que é dele ou tudo.
- **Não conhece nada da aplicação que a usa**, como contas, tokens ou nomes de papéis, nem o Rails ou as nossas outras
  bibliotecas. Só depende de `activesupport`.

## Exemplo

```ruby
Book = Struct.new(:title, :state)
Loan = Struct.new(:reader)

class GuestRole < Abilities::Role
  def initialize
    super

    can(:show, Book) { |book| book.state == "published" }
    audience :public, :all
  end
end

class LibrarianRole < Abilities::Role
  def initialize
    super

    can :manage, Book
    can [:index, :create], Loan
    audience :admin, Book
  end
end

class LibraryAbility < Abilities::Ability
  self.audiences = %i[public owner admin]
end

draft = Book.new("Iracema", "draft")

guest = LibraryAbility.new(roles: [GuestRole.new])
guest.can?(:show, draft)        # => false
guest.authorize!(:show, draft)  # levanta Abilities::AccessDenied
guest.max_audience(Book)        # => :public

librarian = LibraryAbility.new(roles: [GuestRole.new, LibrarianRole.new])
librarian.can?(:show, draft)       # => true
librarian.authorize!(:show, draft) # => true
librarian.max_audience(Book)       # => :admin
librarian.max_audience(Loan)       # => :public
```

## Papéis

As regras são `can`, que concede, e `cannot`, que nega. Cada uma tem ações, recursos e, se precisar, uma condição. O que
nenhuma regra concede é negado.

```ruby
role = Abilities::Role.build do
  can :read, :all
  cannot :read, Loan
  can(:update, Book) { |book| book.state == "draft" }
end

role.can?(:show, Book)    # => true
role.can?(:show, Loan)    # => false
role.can?(:update, draft) # => true
```

- **`:read`** inclui `:index` e `:show`, **`:create`** inclui `:new`, e **`:update`** inclui `:edit`. **`:manage`** é
  qualquer ação, e **`:all`**, qualquer recurso.
- **Vale a última regra que casa** com a ação e com o recurso. Um `cannot` precisa vir depois da concessão que ele
  limita.
- **Uma condição falsa não nega.** A regra só deixa de casar, e uma anterior ainda pode conceder.
- **A condição só é testada com uma instância.** `role.can?(:update, Book)` é `true`: responde se algum livro pode ser
  alterado. Depois de carregar o registro, pergunte de novo com ele.
- **A condição é um bloco ou um Hash**, e nunca os dois. O bloco recebe o recurso e os outros argumentos de `can?`. O
  Hash tem os valores esperados de cada atributo:

  ```ruby
  reviewer = Abilities::Role.build do
    can :show, Book, state: ["draft", "review"]
    can(:comment, Book) { |book, reader| book.state == "review" && reader == "Ana" }
  end

  reviewer.can?(:show, draft)           # => true
  reviewer.can?(:comment, draft, "Ana") # => false
  ```

  Um valor pode ser um só, um Array ou um Range. Um symbol também casa com o texto equivalente. Um Hash dentro de outro
  levanta `ArgumentError`: use um bloco.
- **Um `cannot` com uma condição não nega a classe**, só as instâncias que casam.
- **Uma regra para uma classe vale para as suas subclasses.** Com STI, no ActiveRecord, vale também para a classe pai
  direta, mas não para as instâncias dela: se `Novel` herda de `Book`, `can :show, Novel` responde `true` para `Book`,
  porque alguns livros podem ser vistos. Do mesmo modo, um `cannot :show, Novel` sem condição nega `Book`.
- **O recurso também pode ser um texto ou um symbol**, para o que não tem uma classe. `"Book"` e `Book` são recursos
  diferentes: uma regra para um não vale para o outro.
- **`Role.build`** cria um papel com as regras de um bloco, útil em testes. Os argumentos são os do construtor.

## Ability

`can?`, `cannot?`, `authorize!` e `audience?` recebem os mesmos argumentos que em um papel, e consultam os papéis em
ordem.

- **Basta um papel permitir.** O `cannot` de um papel só vale nele, e não retira o que outro concede.
- **Sem papéis, tudo é negado.**
- **`authorize!`** retorna `true` ou levanta um erro. Em um papel, retorna o recurso.

### Erros

```ruby
begin
  guest.authorize!(:show, draft)
rescue Abilities::AccessDenied => e
  [e.message, e.action, e.subject.title] # => ["You are not authorized to access this page.", :show, "Iracema"]
end
```

- **`Abilities::AccessDenied`** tem a ação em `action`, o recurso em `subject` e os outros argumentos em `conditions`. A
  mensagem vem de `message:`, em `authorize!`, ou de `unauthorized.default`, no I18n.
- **Se nenhum papel autorizar, o erro é o do primeiro.**
- **Em `authorize!`, uma exceção em uma condição não interrompe a consulta.** Qualquer erro, e não só uma negativa, leva
  ao próximo papel. Se um deles autorizar, a exceção é descartada, sem nenhum registro.
- **Em `can?` e `cannot?`, a exceção interrompe**, a menos que um papel anterior já tenha permitido.

## Audiências

Uma ação responde se algo pode ser feito. Uma audiência responde **que parte do recurso** o ator alcança, para que a
aplicação escolha os registros e os campos que vai mostrar.

```ruby
class EditorRole < Abilities::Role
  def initialize
    super

    audience :admin, :all
    revoke_audience :admin, Loan
    audience :owner, Loan
  end
end

editor = LibraryAbility.new(roles: [EditorRole.new])
editor.audience?(:admin, Loan) # => false
editor.max_audience(Loan)      # => :owner
editor.max_audience(Book)      # => :admin

LibraryAbility.meet_audience(:public, :admin) # => :public
```

- **`self.audiences`** é a escala da aplicação, **da mais restrita à mais ampla**. Os nomes são livres, e as subclasses
  a herdam. Sem ela, `max_audience` e `meet_audience` levantam um erro.
- **`max_audience`** é o nível mais amplo que algum papel concede. **Sem nenhuma concessão, é o mais restrito da
  escala**, e não `nil`: quem consulta precisa também autorizar a ação.
- **`meet_audience`** é a mais restrita das duas. Serve para atender um pedido de quem quer ver menos, sem nunca passar
  do que ele alcança. Só use níveis da escala: comparar um deles com um nível desconhecido levanta um erro.
- **Cada nível é independente.** Conceder `:admin` não concede `:public`, e `audience?(:public, …)` continua `false`.
  Quem aplica a ordem é `max_audience`.
- **`revoke_audience`** retira um nível de um recurso. Precisa vir depois da concessão, e só vale neste papel.
- **`can :manage, :all` concede também todas as audiências**, porque cada uma também é uma regra.

## Carga

Quem carrega a gem é o Bundler. Ela não é recarregada em desenvolvimento: depois de alterá-la, reinicie a aplicação
(@see [o README da família](../README.md#carga)).

## Inspiração

As regras são inspiradas no [CanCanCan](https://github.com/CanCanCommunity/cancancan), com os mesmos nomes e a mesma
precedência. Esta biblioteca não depende dele, e não tem `accessible_by`, os métodos para controllers, as regras por
atributo nem o `alias_action`.
