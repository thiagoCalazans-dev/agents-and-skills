# Delegações

Cada filho lê AGENTS.md, a configuração do projeto e a skill indicada. Em worktree exclusiva, segue a preparação de chief.md. Em revisão compartilhada, lê o SHA sem preparar portas nem trocar de branch. Preserva alterações existentes e devolve o resultado nomeado da skill ao Chief. Não cria worktrees, não delega, não monitora PRs, não faz merge nem acessa produção. Perguntas voltam ao Chief. Para PRs inclua URL, SHA, checks e revisões na última linha exigida pelo T3.

| Papel | Entrada e skill | Ação do Chief ao receber o resultado |
|---|---|---|
| Implementer | Ticket elegível, correção ou CI vermelho via implement. Para documentação e correções documentais use to-docs. Devolva divergências ao Chief em rascunho. Use tdd, diagnosing-bugs e pr. Mantenha os testes, verify-app e a publicação de evidências exigidos por implement. O QA complementa essa verificação. | PR aberto ou atualizado segue para revisão independente do SHA. Bloqueio volta à pessoa. |
| QA | Instância independente com verify-app ou testes funcionais da área. Siga a seção QA do projeto. Sem alterar o produto ou publicar parecer técnico. | Registre SHA, cenários e evidências. Aplique a decisão de QA de chief.md. |
| Reviewer | PR de código ou documentação via code-review, sem edição local. Confira a base do PR, critérios e evidências. | Aplique o ciclo abaixo. |
| Designer | Ticket via prototype. | Apresente alternativas e evidências à pessoa. Devolva a decisão ao Designer. Só após aprovação execute to-tickets em modo de liberação. |
| Teacher | Solicitação direta via teach e research, na pasta de aprendizado. | Devolva a resposta fora do fluxo de tickets. |

Para revisar, indique em --author o provedor que escreveu a mudança. Se houve vários, exclua os demais com --exhausted. Sem autoria conhecida, pare. Use uma nova delegação por revisão com o pedido original, achados anteriores e objeções. Mudanças solicitadas voltam ao autor. Rodadas esgotadas ou dúvidas sem resposta exigem decisão humana. Aprovação retorna ao Chief para nova leitura do tracker e da trava. A spec fecha somente com o merge do PR documental.
