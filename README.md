<a href="https://authzero.dev"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/authzerodotdev/authzerodotdev/main/logo-light.png"><img src="https://raw.githubusercontent.com/authzerodotdev/authzerodotdev/main/logo-dark.png" alt="AuthZero" width="228"></picture></a>

# Sign a GitHub Actions job in without a secret

This job gets an access token from [AuthZero](https://authzero.dev) with the token that GitHub gives to each job. Then it reaches other servers only through the sandbox proxy, which lets it call the hosts you allow and adds the keys it needs. Nothing is stored in the settings of the repository.

[![check](https://github.com/authzerodotdev/sandbox-check/actions/workflows/check.yaml/badge.svg)](https://github.com/authzerodotdev/sandbox-check/actions/workflows/check.yaml)

## How it works

1. The [workflow](.github/workflows/check.yaml) asks GitHub for an OpenID Connect token. It needs `id-token: write`.
2. [agent.sh](agent.sh) exchanges it at AuthZero for an access token. With it, the job says what it is going to do.
3. AuthZero knows the repository and the branch from the token and gives the job only what this sandbox may do.
4. The job uses the access token as the password of an HTTPS proxy.

## What it checks

| Check | Result |
|---|---|
| A host on the list | reached |
| A host that is not on the list | refused |
| Another port than the one on the list | refused |
| An API that needs a key | the proxy adds it, and the job never sees it |
| A method without a permission | refused |
| curl, Python with `requests` and `httpx`, Node.js, `gh` | work through the proxy |
| A WebSocket | works through the proxy |

## Use it for your own job

Set up a sandbox in your tenant as in the [guide](https://developers.authzero.dev/sandboxes/platforms), copy both files, and change `tenant`, `client_id` and the audience in the workflow. The tenant in this repository accepts only this repository.

[Documentation](https://developers.authzero.dev/sandboxes) · [isroil@authzero.dev](mailto:isroil@authzero.dev) for questions and security reports.
