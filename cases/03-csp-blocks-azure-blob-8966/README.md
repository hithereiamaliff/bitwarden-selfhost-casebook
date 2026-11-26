# 03. "Send and attachments fail after we moved storage to Azure Blob" (issue #8966)

**Kind:** a bug, open as [#8966](https://github.com/bitwarden/server/issues/8966) since 21 Nov 2026. Reproduced on 2026.11.0, with a workaround that was tested.

## The question

> We moved attachments and Send to Azure Blob storage. Now uploads and downloads fail in the web vault, and the browser console shows content security policy errors for `connect-src`.

## The reply I'd send

> Hi! Thanks, that's a known issue ([#8966](https://github.com/bitwarden/server/issues/8966)). The setup step that builds nginx's content security policy doesn't add your storage account's address, so the browser blocks requests to it.
>
> Until it's fixed, you can set the policy yourself:
>
> 1. Copy the current policy from `./bwdata/nginx/default.conf`: it's the text in quotes after `add_header Content-Security-Policy`.
> 2. Add your account's address after `connect-src 'self'`, for example `https://youraccount.blob.core.windows.net`.
> 3. Put the whole policy in `./bwdata/config.yml`, in double quotes:
>
>    ```yaml
>    nginx_header_content_security_policy: "default-src 'self'; ... connect-src 'self' https://youraccount.blob.core.windows.net ...; ..."
>    ```
>
> 4. Run `./bitwarden.sh rebuild` and `./bitwarden.sh restart`.
>
> One thing to remember: a custom policy also freezes the policy. If a later release changes Bitwarden's default policy, your server keeps the old one until you update or remove this setting. So it's worth checking after each update, and removing it once the fix ships.

## What the run showed

From [transcript.md](transcript.md):

1. **As generated:** `connect-src 'self' wss://vault.casebook.test https://api.pwnedpasswords.com https://api.2fa.directory`.
2. **With Send and attachments pointed at an Azure Blob account,** after a rebuild and restart:
   - the generated policy was unchanged, with no storage origin
   - `bwcheck --bwdata` read both connection strings and failed the check: "The content security policy blocks https://casebookexample.blob.core.windows.net"
3. **With the custom policy in `config.yml`:** `connect-src` gained the origin, and `bwcheck` passed.
4. **Put back:** the lab's settings were restored afterwards.

The Azure account was made up, and its key was the word "placeholder", so nothing was uploaded. The case checks the policy the server sends, which is what the browser enforces.

## A note for the team

Confirmed on 2026.11.0, and the `config.yml` workaround works. The fix the issue proposes, adding origins from the configured connection strings, would also cover the case where Send and attachments use different accounts. A self-hosting docs note about the workaround would help until a release ships.

## Run it

On the Bitwarden host, as the `bitwarden` user:

```bash
bash cases/03-csp-blocks-azure-blob-8966/repro.sh
```

It rebuilds and restarts Bitwarden three times, and restores the settings at the end.
