# Contributing

Thanks for helping make these notes better. This is a personal learning repo, so small, focused fixes are the most welcome.

## Good contributions

- Fix a wrong fact, broken command or outdated limit (link the AWS docs page)
- Make an explanation clearer, or add a real-world example
- Report a lab step that failed, with the error message
- Add an interview question with a solid answer

## How to contribute

1. Open an issue first for anything bigger than a typo, so we agree on the idea.
2. Fork the repo and create a branch: `git checkout -b fix/m07-rule-order`
3. Keep the existing style: short sections, tables and code blocks, plain English.
4. Open a pull request and fill in the checklist.

## Rules for labs and code

- Never commit AWS access keys, account IDs, passwords or `.tfstate` files.
- Every lab must have a **cost warning** and a **cleanup** section.
- Prefer AWS CLI and Terraform over console-only steps, so labs are repeatable.
- Run `terraform fmt -recursive` and `shellcheck` before pushing. CI runs them too.

## Folder layout for a new week

Copy [`templates/Week-NN-Service/`](templates/Week-NN-Service/) and rename it, for example `Week-01-IAM/`.

By contributing you agree that your code is licensed under MIT and your written content under CC BY 4.0, like the rest of the repo, and that you follow the [Code of Conduct](CODE_OF_CONDUCT.md).
