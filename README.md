# Maré e Brasa — pacote SOUTHAXIS (MVP integrado)

Este pacote preserva o protótipo visual original e acrescenta uma primeira camada funcional de integração:

- Website público original em `index.html`.
- Envio de pedidos de reserva para `/api/reservations`.
- Envio de encomendas para `/api/orders`, com preço recalculado no servidor.
- Endpoint de leitura do cardápio em `/api/menu`.
- Cloudflare Pages Functions em `functions/api/`.
- Migração operacional adicional em `supabase/migrations/20261220130000_production_backend.sql`.
- Migração de fotografias do cardápio em `supabase/migrations/20261220140000_menu_photo_management.sql`.
- Painel autenticado em `/gestao/`, com reservas, encomendas, gestão completa do cardápio e gestão básica de perfis.
- O cardápio público tenta carregar os artigos activos do endpoint `/api/menu`; se o endpoint não estiver configurado, mantém os dados demonstrativos locais.

**Estado:** código preparado, mas ainda não está ligado às contas do utilizador, não foi publicado e não pode ser considerado produção até completar a configuração e os testes descritos abaixo. Os dados e preços do cardápio são demonstrativos e precisam de confirmação do restaurante.

## 1. O que mudou

O formulário de reservas e o formulário de encomendas deixaram de apresentar a confirmação simulada do protótipo: passam a chamar Cloudflare Pages Functions. As Functions validam os dados e usam a chave `service_role` exclusivamente no servidor para gravar no Supabase. O navegador nunca recebe essa chave.

O painel em `/gestao/` usa Supabase Auth com a chave pública `anon`/`publishable`. O acesso aos dados depende dos perfis e das políticas RLS da base de dados. A antiga entrada demonstrativa `#admin` é encaminhada para `/gestao/`.

## 2. Configuração pelo telemóvel — ordem recomendada

### A. Supabase

1. Criar um projecto Supabase.
2. Abrir **SQL Editor**.
3. Executar primeiro o ficheiro `supabase/migrations/20261220110800_initial_schema.sql`.
4. Executar depois `supabase/migrations/20261220130000_production_backend.sql`.
5. Executar por fim `supabase/migrations/20261220140000_menu_photo_management.sql`.
6. Em **Authentication → Users**, criar o utilizador proprietário com o email que será usado no painel.
7. Abrir os detalhes do utilizador e copiar o UUID.
8. No SQL Editor, executar este comando, substituindo os dois valores:

```sql
insert into public.profiles (user_id, display_name, role, is_active)
values ('UUID-REAL-DO-PROPRIETARIO', 'Nome do Proprietário', 'owner', true)
on conflict (user_id) do update set display_name=excluded.display_name, role='owner', is_active=true;
```

9. Em **Project Settings → API**, copiar o Project URL e a chave `anon`/`publishable`. Colocá-los em `gestao/config.js`. Nunca colocar `service_role` nesse ficheiro.

### B. Cloudflare Pages Functions — segredos

No projecto Cloudflare, abrir **Settings → Variables and Secrets** (o nome pode variar) e adicionar como segredos:

- `SUPABASE_URL` = Project URL do Supabase.
- `SUPABASE_SERVICE_ROLE_KEY` = chave `service_role` do Supabase.

A chave `service_role` só deve existir como segredo no ambiente servidor da Cloudflare. Não a enviar por mensagem, não a guardar no GitHub e não a colocar em `gestao/config.js`.

### C. GitHub

1. Criar um repositório privado.
2. Carregar o conteúdo desta pasta para a raiz do repositório, mantendo `index.html`, `functions/`, `gestao/`, `assets/` e `supabase/` nos caminhos actuais.
3. Não carregar chaves secretas nem ficheiros `.env` reais.

### D. Cloudflare

1. Ligar o repositório GitHub ao Cloudflare Pages/Workers Builds, conforme a opção apresentada na conta.
2. Directório de saída: `.` (raiz deste projecto).
3. Não é necessário comando de build para este pacote estático.
4. Confirmar que a pasta `functions/` está na raiz do projecto para activar as Pages Functions.
5. Configurar os dois segredos da secção B e voltar a publicar depois de os guardar.

## 3. Criar funcionários e gerentes

1. Criar cada conta em Supabase → Authentication → Users (desactivar sign-ups públicos se não forem necessários).
2. No painel `/gestao/`, entrar como proprietário.
3. Abrir **Equipa** e registar o UUID, nome e papel da pessoa.
4. A pessoa entra com o seu próprio email e palavra-passe.

O painel não cria a palavra-passe de Auth por razões de segurança. O utilizador Auth deve existir antes de associar o perfil.

## 4. Endpoints

- `GET /api/menu` — devolve artigos activos.
- `POST /api/reservations` — valida e regista pedido pendente, gera código não sequencial e rejeita duplicação activa provável para o mesmo telefone/data.
- `POST /api/orders` — valida artigos activos, confirma mesa activa se indicada, calcula preços a partir da base de dados e grava encomenda/linhas.

## 5. Limitações que ainda exigem validação antes de produção

- O cardápio público original ainda apresenta os artigos/preços incorporados no HTML; o endpoint `/api/menu` já existe, mas a sincronização visual automática do cardápio com a base de dados ainda precisa de ser ligada.
- A confirmação de reservas ainda precisa de uma regra transaccional de capacidade/horários e atribuição de mesa para evitar conflitos concorrentes.
- A validação de duplicações é básica; deve ser complementada com janela temporal e política de reservas do restaurante.
- Não está configurado Turnstile/rate limiting anti-abuso nos formulários públicos.
- A gestão de horários, feriados, pausas, capacidade por turno, conflitos de mesas, relatórios avançados e notificações WhatsApp/SMS ainda não está concluída.
- O painel de reservas ainda não inclui edição integral do pedido, atribuição visual de mesa ou calendário operacional completo.
- A gestão de funcionários cria/actualiza perfis, mas a criação de utilizadores Auth é feita no painel Supabase.
- O painel de cardápio permite criar, editar, publicar/pausar e apagar artigos; enviar/remover fotografias; gerir descrição, categoria, preço, ordem e destaque. O upload de fotos exige a terceira migração SQL.
- O catálogo e os preços são dados de demonstração; confirmar tudo antes de aceitar encomendas reais.
- Testar no telemóvel, em especial o formulário de reserva, carrinho, QR por mesa, login, RLS e permissões de cada papel.

## 6. Segurança

- Nunca expor `SUPABASE_SERVICE_ROLE_KEY` no browser.
- Manter RLS activa nas tabelas privadas.
- Desactivar registo público de utilizadores se o restaurante não aceitar auto-registo.
- Usar contas individuais.
- Não considerar o endereço `/gestao/` como segurança por si só: a segurança real está no Supabase Auth, grants e RLS.
- Fazer primeiro testes com dados fictícios num projecto Supabase de desenvolvimento.
