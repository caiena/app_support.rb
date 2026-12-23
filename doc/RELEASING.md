# Versões e releases

As cinco gems têm sempre a mesma versão, a do arquivo `VERSION`, e uma só tag. A `actions` depende da `params`, e a
`app_support` das outras quatro, exatamente nessa versão.

## Branches

| Branch | O que tem | Versão |
| --- | --- | --- |
| `main` | o desenvolvimento da próxima versão | sempre `x.y.z-dev` |
| `version/x` | os releases `x.y.z`, do primeiro alpha à versão final | a do último release |
| `version/x.y` | correções de um minor antigo, só quando for preciso | a do último release |

- **Tudo o que é novo entra na `main`**, inclusive as correções.
- **A `version/x` só recebe o que vem da `main`**, e os seus próprios commits de release. Esses commits não voltam para a
  `main`.
- **Uma versão `-dev` nunca é publicada.** Não tem tag, e nenhuma aplicação deve usá-la: serve só para reconhecer o
  código em desenvolvimento. Para testar algo antes do release, publique um alpha, um beta ou um rc.

## Números

- **Antes da `1.0.0`**, uma mudança incompatível sobe o minor (`0.1.0` → `0.2.0`), e o resto sobe o patch.
- **A partir da `1.0.0`**, uma mudança incompatível sobe o major, uma novidade sobe o minor, e uma correção sobe o patch.
- Os pré-releases são `x.y.z-alpha.n`, `x.y.z-beta.n` e `x.y.z-rc.n`.

## Durante o desenvolvimento

Descreva a mudança no `CHANGELOG.md` de cada gem que mudou, na seção da próxima versão, sem o `-dev`. As outras sobem de
versão sem uma entrada.

## Criando a `version/x`

Quando começamos a preparar o primeiro release de um major:

```bash
git checkout -b version/0 main
```

A `main` passa então para a próxima versão. Altere `VERSION`, por exemplo para `0.3.0-dev`, e:

```bash
git checkout main
bundle lock --local  # atualiza o Gemfile.lock
git commit -am "bump dev version: v0.3.0-dev"
```

## Fazendo um release

Na `version/x`, com a CI verde:

1. Altere `VERSION`, por exemplo para `0.2.0`, e rode `bundle lock --local`.
2. Se for uma versão final, altere também a tag dos exemplos do [README](../README.md#uso).
3. Faça o commit, só com essas alterações, e a tag:

   ```bash
   git commit -am "release: v0.2.0"
   git tag -a v0.2.0 -m "v0.2.0"
   ```

4. Envie a branch, espere a CI, e só então envie a tag. **Uma tag publicada não muda mais**: se algo estiver errado, faça
   outro release.
5. Se for uma versão final, altere a tag dos exemplos do README também na `main`, que é o que o GitHub mostra.

## Corrigindo uma versão publicada

A correção entra primeiro na `main`, com a sua entrada no `CHANGELOG.md`, e depois é copiada para a `version/x`:

```bash
git checkout version/0
git cherry-pick -x <commit>
```

Só faça a correção direto na `version/x` se o código não existir mais na `main`.

Se a `version/x` já estiver em um minor mais novo, crie a `version/x.y` a partir da última tag do minor antigo:

```bash
git checkout -b version/0.2 v0.2.0
```

## Em aberto

Ainda não decidimos como a `version/x` recebe da `main` o próximo minor, como a `0.3.0`: com um merge ou com cherry-picks.
