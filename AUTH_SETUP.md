# Login e acesso administrativo NM Calçados

## Login Google

O aplicativo inicia o Google OAuth com Supabase Auth e troca o código de retorno por uma sessão segura em cookie na rota `/auth/callback`.

1. No Google Cloud Console, crie um OAuth Client ID do tipo Web.
2. No Supabase, em **Authentication → Sign In / Providers → Google**, habilite Google e cadastre o Client ID e Client Secret.
3. No Google Cloud, cadastre como URI de redirecionamento autorizada: `https://qhemctghlsvfakybuglr.supabase.co/auth/v1/callback`.
4. No Supabase, configure **Site URL** e **Additional Redirect URLs** com os endereços locais e de produção da aplicação, incluindo `/auth/callback`.

## Cadastro e login de clientes

O cadastro por e-mail usa senha (mínimo de 8 caracteres) e coleta nome, telefone e endereço de entrega. Com a confirmação de cadastro habilitada, o Supabase envia um código de seis dígitos; a tela o valida antes de permitir o login. O endereço e telefone informados ficam associados aos metadados da conta no Supabase Auth; o checkout exige sessão autenticada e usa o e-mail confirmado da própria sessão. O login Google continua disponível.

Para usuários externos, configure SMTP transacional (por exemplo Resend, Postmark ou AWS SES) em **Authentication → Emails → SMTP Settings** e ajuste o modelo **Confirm signup** para exibir `{{ .Token }}`. Verifique e autentique o domínio de envio antes de usar. O SMTP padrão do Supabase é limitado e não é adequado para entrega ampla.

## Primeira conta administrativa

Configure `STORE_OWNER_EMAIL` no ambiente do servidor com o mesmo e-mail verificado da conta Google responsável. Entre pelo botão Google e use **Ativar acesso de responsável da loja** uma única vez. A função é gravada em `app_metadata` pelo endpoint administrativo; não use metadados editáveis pelo próprio usuário.

Nunca coloque Client Secret, chave SMTP ou chave Supabase de servidor no código público ou em variáveis `NEXT_PUBLIC_*`.
