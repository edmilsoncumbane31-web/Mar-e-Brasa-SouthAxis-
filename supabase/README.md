# Supabase — notas da migração inicial

A migração é um ponto de partida, não uma integração pronta. Aplica RLS a todas as tabelas e restringe permissões SQL antes de criar políticas. O menu activo é público apenas para leitura; reservas e encomendas não recebem inserções anónimas.

## Sequência

1. Use primeiro um projecto de desenvolvimento.
2. Reveja a migração e execute-a com SQL Editor ou com o seu fluxo de migrations.
3. Crie a conta do proprietário em Auth; insira o UUID em `public.profiles` com papel `owner`.
4. Faça testes negativos com `anon`, e testes positivos com utilizadores `staff` e `owner`. Acrescente testes pgTAP em `supabase/tests/` antes de produção.
5. Planeie como criar perfis, recuperar acessos, remover utilizadores, auditar alterações e armazenar imagens.

**Limite deliberado:** a UI do protótipo não chama estas tabelas. Nenhuma permissão pública de escrita está configurada. Para reservas/encomendas, implemente um endpoint servidor que valide campos, preços e disponibilidade e que evite abuso. O preço submetido pelo browser nunca deve ser aceite como fonte de verdade.

A função `has_staff_access()` considera `owner` como equipa; apenas `owner` pode gerir perfis/papéis. Não conceda privilégios de `service_role` ao navegador. Novas tabelas expostas devem ter grants e RLS avaliados em conjunto.
