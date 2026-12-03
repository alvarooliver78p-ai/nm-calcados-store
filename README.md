# NM Calçados

Loja demonstrativa de calçados em pt-BR, com catálogo, tamanhos e estoque, conta de cliente, sacola, pedidos e checkout hospedado Stripe. O tema visual foi criado especificamente para a NM Calçados.

## O que já está preparado

- Catálogo fictício com seis modelos, variações por numeração e disponibilidade consultada no Supabase.
- Cadastro e login de clientes com Supabase Auth. Pedidos da conta são isolados pelas políticas RLS.
- Painel de loja com criação de produtos e ajustes de estoque por tamanho, restrito a quem tiver `store_role=admin` em `app_metadata`.
- Checkout Stripe hospedado em modo de teste (`sk_test_` obrigatório). O preço é sempre lido no banco, o estoque é reservado no servidor e confirmado/liberado por webhook. Nenhum dado de cartão é digitado na loja.
- Na ausência de credenciais, o preview roda em modo de demonstração local, com pedidos e login apenas simulados.

## Rodar localmente

1. Instale Node.js 20.9+ e pnpm ou npm.
2. Copie `.env.example` para `.env.local` e preencha os valores no seu computador ou no cofre de variáveis da hospedagem. Nunca publique esse arquivo.
3. `pnpm install` e `pnpm dev` (ou os comandos equivalentes do npm).
4. Abra `http://localhost:3000`.

## Configuração das integrações

O Supabase do projeto de demonstração já está criado em São Paulo e recebeu o esquema, políticas de segurança e catálogo inicial. Use o arquivo `supabase/setup.sql` como referência do esquema aplicado. A migração de recuperação de checkout está em `supabase/migrations/202611270001_release_failed_checkout.sql`.

Defina no ambiente do servidor:

- `NEXT_PUBLIC_SUPABASE_URL` e `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` para o navegador.
- `SUPABASE_SECRET_KEY` apenas como segredo do servidor. Não use a chave `service_role`/secret no frontend.
- `STRIPE_SECRET_KEY` com uma chave de teste da conta “Área restrita de 4L Nexus”; o servidor recusa `sk_live_`.
- `STRIPE_WEBHOOK_SECRET` com o segredo do endpoint de webhook Stripe de teste apontando para `/api/stripe/webhook`.
- `NEXT_PUBLIC_SITE_URL` com a origem pública da implantação.
- `STORE_OWNER_EMAIL` com o e-mail verificado da pessoa responsável pela loja. Depois de criar essa conta pela tela de cadastro, clique no acesso do painel para ativar a função administrativa.

O webhook precisa receber `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed` e `checkout.session.expired`. Stripe Checkout é hospedado e usa métodos de pagamento disponíveis na conta. A disponibilidade de Pix ou boleto depende da configuração e elegibilidade da conta Stripe.

## Observações

Este projeto é um ponto de partida funcional de demonstração, não uma operação comercial pronta para produção. Conteúdo, preços, imagens ilustradas, frete e dados de exemplo devem ser revisados antes de qualquer venda real. O Stripe está deliberadamente travado em modo de teste; não remova a verificação `sk_test_` sem uma revisão específica de produção.

## Acesso por código e gestão segura

- A tela de conta envia um código de seis dígitos por e-mail usando Supabase Auth. No painel Supabase, ajuste **Authentication → Email Templates → Magic Link** para exibir `{{ .Token }}`; sem isso o e-mail pode continuar enviando um link em vez do código.
- O código confirma que a pessoa controla aquela caixa de e-mail; não é uma validação de identidade civil. O Supabase limita e expira códigos conforme as configurações de Auth.
- Para liberar o primeiro administrador, configure `STORE_OWNER_EMAIL`, cadastre essa pessoa por OTP e use **Ativar acesso de responsável da loja**. A autorização fica em `app_metadata`, não em metadados editáveis pelo usuário.
- O painel permite adicionar produtos com imagem PNG/JPG/WebP (máximo 5 MB), descrição, categoria, preço promocional e preço anterior; o estoque por tamanho e os pedidos também são administrados ali.
- Fotos ficam no bucket público `product-images` para aparecerem na vitrine; as regras de Storage permitem envio e remoção somente ao administrador. O banco armazena a URL, e a API confere se ela pertence a esse bucket.
- O backend próprio do site usa rotas Next.js (`/api/products`, `/api/checkout`, `/api/account/orders` e `/api/admin/*`). As rotas que alteram dados exigem a origem do site e as operações administrativas exigem sessão válida e papel de administrador.
- Para uma instalação nova, `supabase/setup.sql` inclui o campo de foto e os limites do bucket. Em uma instalação existente, aplique `supabase/migrations/202612020001_product_images.sql` antes de salvar produtos com fotos.
