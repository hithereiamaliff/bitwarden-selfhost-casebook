# The cases

Four self-hosting questions, each reproduced on the lab server on 26 Nov 2026 (Bitwarden 2026.11.0).

| Case | The question | What the reproduction settled | Kind |
|---|---|---|---|
| [01](01-cli-ignores-system-ca/) | We installed our CA, but the CLI still fails | Node ignores the system's CA store, so `curl` works but `bw` doesn't, until `NODE_EXTRA_CA_CERTS` is set | Documented; error-message feedback |
| [02](02-emails-never-arrive/) | Emails never arrive, and there are no errors | The installer's `REPLACE` counts as "not set", so mail is dropped silently, even though the portal reports success | Configuration; product feedback |
| [03](03-csp-blocks-azure-blob-8966/) | Send and attachments fail with Azure Blob storage | #8966 confirmed: the generated policy leaves out the storage origin. A custom policy in `config.yml` fixes it | Bug, with a tested workaround |
| [04](04-lite-logs-stop-8965/) | Lite stopped writing logs after 2026.11.0 | Two problems. 2026.11.0 no longer writes the daily logs to the data volume (2026.10.1 does), and capitalised settings crash the start-up step | Regression and a separate bug |

Each folder has:
- **README.md:** the question, the reply I'd send, what the run showed, and a note for the team
- **repro.sh:** the reproduction, to run on the Bitwarden host
- **transcript.md:** exactly what `repro.sh` printed on the lab server
