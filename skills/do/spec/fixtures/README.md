# /do spec fixtures

What these files are, and the policy every fixture follows, is in [`skills/_support/spec/fixtures/README.md`](../../../_support/spec/fixtures/README.md). In short: the raw output of one read-only `gh` call against a public repository, or synthesised by hand.

## Recorded

Each was recorded from the repository root, after checking that `gh repo view sgbett/dotfiles-claude --json visibility` prints `PUBLIC`. The GraphQL request files are written from the code's own query and variables, so `issue_query_spec.rb` fails if the query changes without the fixtures being recorded again.

```sh
F=skills/do/spec/fixtures
request() {
  ruby -I skills/_support/lib -r skill_support -r ./skills/do/lib/do/issue_query -r json \
    -e 'puts JSON.pretty_generate("query" => Do::IssueQuery::QUERY, "variables" => Do::IssueQuery.variables(ARGV[0], Integer(ARGV[1])))' \
    "$1" "$2"
}

request sgbett/dotfiles-claude 24 > $F/graphql/issue-24.request.json
gh api graphql --hostname github.com --input $F/graphql/issue-24.request.json > $F/graphql/issue-24.json

request sgbett/dotfiles-claude 25 > $F/graphql/pull-request-25.request.json
gh api graphql --hostname github.com --input $F/graphql/pull-request-25.request.json > $F/graphql/pull-request-25.json

request sgbett/dotfiles-claude 99999 > $F/graphql/missing-issue.request.json
gh api graphql --hostname github.com --input $F/graphql/missing-issue.request.json \
  > $F/graphql/missing-issue.json 2> $F/graphql/missing-issue.stderr

gh repo view https://github.com/sgbett/dotfiles-claude.git --json nameWithOwner,url > $F/repo-view/origin.json
```

`issue-24.json` holds #24 once delivered: closed, every box of its breakdown comment ticked, a second comment after it and no branches left, so the specs that tick a box untick one first; `pull-request-25.json` what GitHub answers for a pull request's number, and `missing-issue.json` its `NOT_FOUND` for a number that names nothing.

`preflight check`'s fixtures were recorded the same way, after also checking that `gh repo view bettison-org/ai-software-architect --json visibility` prints `PUBLIC`. Its three queries' requests come from `Do::CheckQuery`, and `check_query_spec.rb` checks them against the code in the same way. The contents call reads at the base commit `base-master.json` records.

```sh
F=skills/do/spec/fixtures
check_request() {
  ruby -I skills/_support/lib -r skill_support -r ./skills/do/lib/do/check_query -r json -e '
    value = ARGV[1] == "issue_variables" ? Integer(ARGV[3]) : ARGV[3]
    puts JSON.pretty_generate("query" => Do::CheckQuery.const_get(ARGV[0]),
                              "variables" => Do::CheckQuery.public_send(ARGV[1], ARGV[2], value))' "$@"
}

check_request ISSUE_QUERY issue_variables sgbett/dotfiles-claude 24 > $F/graphql/check-issue-24.request.json
gh api graphql --hostname github.com --input $F/graphql/check-issue-24.request.json > $F/graphql/check-issue-24.json

check_request BASE_QUERY base_variables sgbett/dotfiles-claude master > $F/graphql/base-master.request.json
gh api graphql --hostname github.com --input $F/graphql/base-master.request.json > $F/graphql/base-master.json

check_request BASE_QUERY base_variables sgbett/dotfiles-claude 'feat/#24+no-such-branch' \
  > $F/graphql/base-missing.request.json
gh api graphql --hostname github.com --input $F/graphql/base-missing.request.json > $F/graphql/base-missing.json

check_request PULL_REQUESTS_QUERY pull_request_variables sgbett/dotfiles-claude feat/24-hlr-do-and-copilot-check-move \
  > $F/graphql/pull-requests-24.request.json
gh api graphql --hostname github.com --input $F/graphql/pull-requests-24.request.json > $F/graphql/pull-requests-24.json

gh repo view https://github.com/sgbett/dotfiles-claude.git --json nameWithOwner,parent,viewerPermission \
  > $F/repo-view/push-origin.json
gh repo view https://github.com/bettison-org/ai-software-architect.git --json nameWithOwner,parent,viewerPermission \
  > $F/repo-view/fork.json

gh api --hostname github.com -X GET repos/sgbett/dotfiles-claude/contents/.claude/rules \
  -f ref=6b9895d961416bbb7561778aff4e651822796e9e \
  > $F/contents/rules-not-found.json 2> $F/contents/rules-not-found.stderr
```

`check-issue-24.json` is #24 as GitHub names its repository, with its default branch, `base-master.json` and `base-missing.json` a base branch that exists and one that doesn't, `pull-requests-24.json` the branch with no pull request open, `push-origin.json` this repository through its push URL, `fork.json` a fork and its parent, each with the viewer's permission on it, and `rules-not-found.json` the 404 for an absent `.claude/rules/`.

`record`'s one recording is #24 through REST, recorded the same way after the same check: the issue body, which `closes` and `preflight facts` read. The GraphQL query is pre-flight's, so `record` reuses `issue-24.json`.

```sh
F=skills/do/spec/fixtures
gh api --hostname github.com -X GET repos/sgbett/dotfiles-claude/issues/24 > $F/rest/issue-24.json
```

`record closes --branch` reads the pull requests open on the branch, and the body of the one it brings into line, recorded the same way after the same check. No pull request on this repository is open, so its query, written from `Do::OpenPullRequests`' own query and variables, is recorded for the branch of #50, merged since: `open-pull-requests-none.json` is GitHub's answer for a branch with none open. `open-pull-requests-50.json` was recorded with the same query, its states filter swapped for `MERGED`, to give a real pull request's node, which asks nothing of its state: its author, head repository, base and closing list, #49, which its body links, so the part linked by hand is empty. `pull-50.json` is that pull request's body through REST, whose `Closes #49` names neither #24 nor a sub-issue of it. `open_pull_requests_spec.rb` checks both requests against the code.

```sh
F=skills/do/spec/fixtures
open_request() {
  ruby -I skills/_support/lib -r skill_support -r ./skills/do/lib/do/open_pull_requests -r json \
    -e 'query = Do::OpenPullRequests::QUERY
        query = query.sub("states: [OPEN]", "states: [#{ARGV[2]}]") if ARGV[2]
        puts JSON.pretty_generate("query" => query, "variables" => Do::OpenPullRequests.variables(ARGV[0], ARGV[1]))' "$@"
}

open_request sgbett/dotfiles-claude feat/49-hlr-do-opens-a-pr-ready > $F/graphql/open-pull-requests-none.request.json
gh api graphql --hostname github.com --input $F/graphql/open-pull-requests-none.request.json \
  > $F/graphql/open-pull-requests-none.json

open_request sgbett/dotfiles-claude feat/49-hlr-do-opens-a-pr-ready MERGED \
  > $F/graphql/open-pull-requests-50.request.json
gh api graphql --hostname github.com --input $F/graphql/open-pull-requests-50.request.json \
  > $F/graphql/open-pull-requests-50.json

gh api --hostname github.com -X GET repos/sgbett/dotfiles-claude/pulls/50 > $F/rest/pull-50.json
```

`CopilotSignal`'s two recordings are the rules for a base branch, which `check` and `record closes` read, recorded the same way after also checking that `gh repo view sgbett/bsv-ruby-sdk --json visibility` prints `PUBLIC`: `branch-rules-copilot.json` holds a `copilot_code_review` rule beside a status-check rule, and `branch-rules-none.json` is this repository's empty list. A contents 404 reads the same for any path, so an absent `.github/copilot-instructions.md` is `rules-not-found.json` again.

```sh
F=skills/do/spec/fixtures
gh api --hostname github.com -X GET repos/sgbett/bsv-ruby-sdk/rules/branches/master -f per_page=100 \
  > $F/rest/branch-rules-copilot.json
gh api --hostname github.com -X GET repos/sgbett/dotfiles-claude/rules/branches/master -f per_page=100 \
  > $F/rest/branch-rules-none.json
```

`CiSignal`'s two recordings are the merged pull requests into `master`, recorded the same way, after the same check that `gh repo view sgbett/bsv-ruby-sdk --json visibility` prints `PUBLIC`, their requests written from `Do::CiSignal`'s own query and variables, which `ci_signal_spec.rb` checks against the code: `ci-signal-none.json` is this repository's, whose latest merge, #47, had no check rollup on its head, and `ci-signal-present.json` the SDK's, whose latest merge, #932, had checks on its head and isn't the first pull request listed.

```sh
F=skills/do/spec/fixtures
ci_request() {
  ruby -I skills/_support/lib -r skill_support -r ./skills/do/lib/do/ci_signal -r json \
    -e 'puts JSON.pretty_generate("query" => Do::CiSignal::QUERY, "variables" => Do::CiSignal.variables(ARGV[0], ARGV[1]))' \
    "$1" "$2"
}

ci_request sgbett/dotfiles-claude master > $F/graphql/ci-signal-none.request.json
gh api graphql --hostname github.com --input $F/graphql/ci-signal-none.request.json > $F/graphql/ci-signal-none.json

ci_request sgbett/bsv-ruby-sdk master > $F/graphql/ci-signal-present.request.json
gh api graphql --hostname github.com --input $F/graphql/ci-signal-present.request.json > $F/graphql/ci-signal-present.json
```

`Checklist`'s recordings are GitHub's renders of five synthetic bodies through its stateless Markdown endpoint, which reads no repository: `markdown/<name>.md` is the body sent and `markdown/<name>.html` what GitHub returned, and `checklist_renders_spec.rb` holds the boxes `Checklist` counts against the checkboxes GitHub rendered. `lists` holds nested, quoted and ordered boxes, `footnotes` boxes in a referenced and an unreferenced footnote, `html-and-bom` a byte order mark and `<!x` beside `<!X`, `not-boxes` boxes GitHub renders only in some contexts, and `encoded` boxes GitHub finds only once it decodes an escape or a character reference or reads a non-ASCII space or a form feed as a space, beside lines with a vertical tab, which GitHub writes as U+FFFD, and items that start with a link or a bracketed word. A footnote's id carries a hash that changes with every render, so `footnotes.html` records again with other ids.

```sh
F=skills/do/spec/fixtures
for name in lists footnotes html-and-bom not-boxes encoded; do
  gh api markdown -f mode=gfm -F text=@$F/markdown/$name.md > $F/markdown/$name.html
done
```

## Synthesised

The specs build every other case in Ruby (`spec/support/issue_responses.rb`) by changing the recorded #24 answer: untrusted authors, parents, issues above the parent, sub-issues, the labels and blockers of the issue and its sub-issues, other branches and pull requests, cut-off pages and gate lines. Any repository they add is an `example-` one, as no public repository has the sub-issue or blocked-by links they need.

`check`'s other cases are built in `spec/support/check_responses.rb` and the specs themselves: other remotes and forks, pull requests open on the branch, files with a security focus, and the git answers its unit specs expect. Its git layer is tested against real repositories made in each example's sandbox instead; an end-to-end `check` reaches its push URL, `git@github.com:sgbett/dotfiles-claude.git`, through a `GIT_SSH_COMMAND` that serves one of them, never the network.

`CopilotSignal`'s other cases are built in `spec/support/copilot_signal_calls.rb` and its spec: rules of other types, or set by an organisation or an enterprise, a full page, a 404 and a 403, and the instructions present or a directory.

`CiSignal`'s other cases are built in `spec/support/ci_signal_calls.rb` and the specs themselves: no pull request merged into the base, a latest merge listed after an older one, two merged in the same second, a rollup of no checks, answers it can't read, and a failed read.

`record`'s other cases are built in `spec/support/record_calls.rb` and the specs themselves: other ledgers, issue bodies and sub-issues, and every write, whose answers are synthesised rather than recorded. Its gate file and lock are written in each example's sandbox.

`record closes --branch`'s other cases are built in `spec/support/closes_calls.rb` from the recorded #50 node, open: other numbers, authors, heads, bases and closing lists, an issue elsewhere among them, and pull request bodies with and without closing lines of their own, in either line ending, with a bare carriage return, leaving a code fence or HTML comment open, or with a closing line sharing its paragraph or inside a comment, and issues linked by hand. Its push remote pushes to this repository, through `push-origin.json`, or to a synthesised `example-` fork.
