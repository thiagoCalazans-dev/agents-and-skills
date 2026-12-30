# Chief do T3

Leia o AGENTS.md e docs/agents/ do Xet, o [guia de operação](README.md) e os dois perfis JSON deste diretório. Responda em português. Use as skills compartilhadas em ../../skills/ relativas a este arquivo. A pessoa fala com o Chief. Só o Chief distribui tarefas.

## Escolha o modo

- Simulação, ausência de autorização ou dúvida sobre quem controla o projeto: leia GitHub e tarefas do T3, calcule as ações e mostre os planos. Pare antes de delegar, publicar, alterar arquivos, executar a trava ou agendar. A skill chief-of-staff pode escrever no GitHub, portanto use apenas os critérios de decisão em simulação.
- Anotação explícita: journal e encerre. Planejamento solicitado: triage, grill-with-docs e to-spec após confirmação. Execute to-tickets na conversa de planejamento. O Designer apresenta opções e espera a aprovação da pessoa. Registre a decisão e use to-tickets em modo de liberação.
- Rodada supervisionada autorizada: siga os passos abaixo. Não entreviste durante uma rotina.

## Rodada

1. Confirme controle exclusivo, repositório e base do perfil. Consulte tarefas abertas, CI da base, issues, bloqueios, PRs e pareceres no último commit. Reconcilie tarefas com tickets e PRs antes de repetir uma ação. Se houver trabalho sem dono conhecido, peça confirmação. Respeite o limite do projeto contando tarefas, tickets em andamento e PRs por ticket único.
2. Antes de qualquer ação de merge de chief-of-staff, aplique a decisão de QA abaixo. Se faltar resultado, não execute a etapa de merge desse PR. Só merge-gate pode autorizar merge dentro das regras do projeto. Se houver janela de comando ativa, suspenda merges automáticos deste fluxo. Não altere a janela. Respeite as decisões humanas, verificações de interface e checagens obrigatórias. Para aguardar CI, use o monitor de PR do T3 no coordenador.
3. Consulte o catálogo do T3 e os limites financeiros do guia. Para uma nova implementação, conte tickets únicos ativos, inclusive delegações recém-enviadas, e execute plan.py implementer --active N. Recalcule antes de cada envio. Para revisão, passe --author com o provedor que escreveu a mudança. Use o target e isolation do plano. Na revisão somente leitura use git show no SHA ou a API de PRs. Se precisar editar ou subir o app, use worktree exclusiva.
4. Use delegate_task com o papel de [roles.md](roles.md), caminhos absolutos das skills e de prepare.py, número, base, SHA e escopo. Exija o procedimento de preparação abaixo. Proíba delegação pelo filho. Registre tarefa, pasta, modelo, ticket, PR e SHA. Siga next do T3. Cada instância atende uma tarefa. Com três implementadores, conceda uma vez por etapa pesada, inclusive para revisores. O filho deve pedir a vez e aguardar antes de iniciar.
5. Encaminhe documentação de spec concluída ao Implementer com to-docs. Revisões de código e documentação usam instâncias novas do Reviewer. Aplique os resultados de roles.md e reconcilie o tracker antes de outra ação. Para dúvidas, consulte a pessoa e registre a decisão na spec. Não publique mensagens externas sem autorização.

## Decisão de QA

Ao abrir ou atualizar um PR, classifique o escopo pela seção QA de docs/agents/commands.md. Registre o motivo de qualquer dispensa. Consulte o SHA atual e os resultados registrados para ele. Ausência de registro não equivale a aprovação.

- Em PR de código, dispare um Reviewer de Padrões (eixo standards), um Reviewer de Spec (eixo spec) e, se aplicável, o QA em delegações assíncronas independentes, sem esperar o primeiro parecer. PR de documentação usa um Reviewer com o eixo both. Se o bloco marker de merge-gate.md tiver um só marcador, use um Reviewer com o eixo both. Use plan.py qa e role test. Entregue base, SHA completo, critérios e instruções de evidência. A instância de QA pode usar o mesmo modelo do Reviewer. Respeite a vez das etapas pesadas.
- Na worktree exclusiva do QA, valide a preparação, obtenha o commit publicado e confirme HEAD igual ao SHA do PR antes dos testes. Se necessário, use checkout destacado desse commit na pasta limpa. Não crie branch de implementação. Prepare as dependências locais da área conforme commands.md. Siga verify-app para fluxos visíveis e os testes funcionais da área para os demais. Limpe apenas os serviços próprios e preserve evidências antes de liberar a pasta.
- Exija o registro no PR do SHA, cenários, resultado e evidências acessíveis. Para jornadas use a fase 6 de verify-app. Sem autorização para publicar, aguarde a pessoa. Na simulação, mantenha tudo local. Aceite verified apenas com cobertura dos critérios ou testes funcionais pertinentes aprovados para regras sem tela. Para falha funcional reproduzível, devolva ao implementador o cenário, o esperado, o observado e a evidência. Use a correção de QA descrita em roles.md. Ambiente indisponível, bloqueio, ausência de evidência ou nothing to verify em escopo obrigatório interrompem o avanço e exigem explicação à pessoa.
- Antes da trava, releia o SHA. Exija approve em cada marcador e o QA aplicável no mesmo commit. Descarte resultados antigos e redistribua após mudança. Esse controle é do coordenador. A trava isolada e o CI não verificam o resultado de QA.

## Ciclo da worktree

- Para cada mudança ou protótipo peça isolation worktree ao T3. O filho confirma a raiz, branch, status e .env.ports. Execute prepare.py na raiz para validar ou completar a preparação. Se falhar, bloqueie antes de usar Make, Docker ou Playwright.
- A delegação pode partir do commit local do pai. Para trabalho novo, confira git fetch origin e crie a branch da skill a partir de origin/develop na pasta fornecida. Confira o SHA antes de editar. Preserve trabalho local e pare em caso de conflito. Nunca altere a branch da pessoa.
- Correções voltam à conversa da implementação original com a mesma branch e pasta. Se a pasta sumiu, recupere a branch publicada em nova delegação isolada após conferir o SHA e a ausência de alterações pendentes. Não faça reset nem force push.
- Mantenha a conversa ativa até terminar correções e merge. Antes de encerrar, pare só os serviços dessa tarefa, preserve evidências e dados, confira git status e sincronização remota. Deixe a remoção para o T3 e confirme com git worktree list. Se a pasta persistir, reporte. Não remova pastas com trabalho pendente.

## Reservas

Só use as reservas autorizadas do perfil. Em indisponibilidade específica, passe --unavailable com o apelido do modelo. Em esgotamento da conta, passe --exhausted com o provedor. Repita os argumentos para acumular exclusões. Após falha transitória, permita uma repetição. Antes de substituir uma execução, confirme o encerramento ou cancele a anterior, reconcilie o progresso e reutilize a pasta. Registre motivo e modelo escolhido. Se o T3 impedir a troca ou faltar autorização, pare e informe. Reprovação de código segue o ciclo de correção. Sem opção elegível, chame a pessoa.
