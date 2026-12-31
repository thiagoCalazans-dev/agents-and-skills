# T3 Code no Xet

O [perfil da equipe](team.json) define o principal e as reservas. O [perfil do Xet](xet.json) define o isolamento de cada papel. O Chief escreve os tickets com to-tickets. Implementer assume código ou documentação. Reviewer avalia ambos em instância independente. QA verifica o comportamento em paralelo com o Reviewer no mesmo SHA e, quando o bloco `marker` do projeto tem o marcador de QA, publica o parecer de QA exigido pela trava, conforme o risco. Designer só entra em tarefas de protótipo. Teacher fica fora do fluxo. As [cards do Tucano](../../agents/README.md) continuam usando pastas fixas.

## Preparação automática

No projeto Xet do T3, configure um script síncrono na criação de worktrees com `python3 "$HOME/Work/agents-and-skills/orchestrators/t3/prepare.py"`. Ajuste o caminho se mover o repositório. Requer Linux, Python 3.9+, git e ss. O script fica fora da branch que será testada. A trava no diretório Git comum serializa reservas. A lista de worktrees e as portas TCP em escuta determinam o próximo offset. O nome aleatório separa contêineres e volumes mesmo se o offset for reutilizado.

O script prepara somente portas. Instale dependências conforme docs/agents/commands.md quando necessárias. O Chief confere a base, acompanha a correção na mesma pasta e verifica a limpeza conforme [chief.md](chief.md). A remoção efetiva da worktree libera a reserva; após o merge, o `cleanup.py` a faz, como em [chief.md](chief.md). Encerrar ou arquivar a conversa pode manter a pasta e seus dados.

## Simular

Na raiz do Xet, execute com Python 3.9 ou posterior.

```sh
T3=../agents-and-skills/orchestrators/t3
python3 "$T3/plan.py" implementer --active 0
python3 "$T3/plan.py" implementer --active 1 --unavailable flash
python3 "$T3/plan.py" implementer --active 2
python3 "$T3/plan.py" implementer --active 0 --exhausted opencode
python3 "$T3/plan.py" reviewer --author opencode
python3 "$T3/plan.py" qa
python3 -B -m unittest discover -s "$T3"
```

O plano imprime `isolation` e `target` para delegate_task. Informe em `--active` a quantidade de tickets em andamento antes de reservar o próximo. Disponibilidade de modelo, saldo, ocupação da pasta e autorização de cobrança exigem verificação separada. Nenhum comando acima dispara agentes ou altera o GitHub.

## Iniciar pelo T3

Use uma conversa do projeto Xet. Para conferir o estado, envie o texto abaixo.

> Leia ../agents-and-skills/orchestrators/t3/chief.md e execute uma simulação do Xet. Mostre o que faria e os impedimentos.

Para transferir o controle, pause a rotina do Tucano, aguarde as tarefas terminarem e confira os PRs em andamento. Registre na conversa qual coordenador assume e as atribuições ainda abertas. Faça o caminho inverso para voltar ao Tucano. Se o controle estiver incerto, mantenha a simulação.

Para uma rodada supervisionada, selecione o modelo do Chief indicado pelo plano na conversa e peça uma rodada expressamente. O perfil orienta as delegações e não troca o modelo da conversa atual. O T3 não importa estes arquivos automaticamente. Nenhuma rotina é instalada. Para disparos futuros, use [a instrução de rotina](routine.md) em uma conversa configurada com o modelo de rotina.

## Limites financeiros

Use apenas as franquias ativas do ChatGPT, Claude e OpenCode Go. Confira login por assinatura, créditos extras e cobrança por uso antes do primeiro disparo em cada provedor. Se não conseguir confirmar o uso incluído, deixe esse provedor fora da rodada. O plano local não controla a fatura. Não compre créditos nem habilite cobrança adicional. A janela de comando e o autopilot ficam fora deste fluxo.

## Capacidade local

O planejador mede a folga do Linux antes de cada implementação. A aprovação do plano não reserva a pasta. O Chief confere a ocupação e coordena as etapas pesadas conforme a seção Concorrência de docs/agents/commands.md. As outras instâncias continuam lendo e editando enquanto esperam pelos testes.

Os limiares são conservadores. Meça o consumo durante builds e testes reais antes de ampliar a concorrência.
