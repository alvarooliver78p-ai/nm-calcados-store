# Login e acesso administrativo NM Calçados

## Login Google

O aplicativo inicia o Google OAuth com Supabase Auth e troca o código de retorno por uma sessão segura em cookie na rota `/auth/callback`.

1. No Google Cloud Console, crie um OAuth Client ID do tipo Web.
2. No Supabase, em **Authentication → Sign In / Providers → Google**, habilite Google e cadastre o Client ID e Client Secret.
3. No Google Cloud, cadastre como URI de redirecionamento autorizada: `https://qhemctghlsvfakybuglr.supabase.co/auth/v1/callback`.
4. No Supabase, configure **Site URL** e **Additional Redirect URLs** com os endereços locais e de produção da aplicação, incluindo `/auth/callback`.

## Código por e-mail

O fluxo de código de seis dígitos usa Supabase Auth (`signInWithOtp` / `verifyOtp`). Não há um plugin de ChatGPT apropriado para entregar OTP de uma aplicação; plugins de Gmail/caixa postal atuam na caixa do usuário e não no envio de autenticação do site. Para testes, o SMTP padrão do Supabase só envia a endereços autorizados da equipe e tem limites baixos. Para usuários externos, configure SMTP transacional (por exemplo Resend, Postmark ou AWS SES) em **Authentication → Emails → SMTP Settings**. Verifique e autentique o domínio de envio antes de usar.

## Primeira conta administrativa

Configure `STORE_OWNER_EMAIL` no ambiente do servidor com o mesmo e-mail verificado da conta Google responsável. Entre pelo botão Google e use **Ativar acesso de responsável da loja** uma única vez. A função é gravada em `app_metadata` pelo endpoint administrativo; não use metadados editáveis pelo próprio usuário.

Nunca coloque Client Secret, chave SMTP ou chave Supabase de servidor no código público ou em variáveis `NEXT_PUBLIC_*`.
