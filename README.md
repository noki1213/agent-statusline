# agent-statusline

[English](#english) | [日本語](#japanese)

<a name="english"></a>
A custom status line script for [Claude Code](https://claude.ai/code), Antigravity (Windsurf), and GitHub Copilot CLI that displays context usage, rate limit progress bars, and git information.

## Preview

**For Claude Code (`statusline-claude.sh`)**
```
~/path/to/agent-statusline
git: agent-statusline [main]
Claude Sonnet 4.6 │ CTX 12% │ 
5h ┃██░░░░░░░░  24% →    03h 15m
7d █┃██░░░░░░  37% → 5d 08h 14m
```

**For Antigravity (`statusline-agy.sh`)**
```
~/path/to/agent-statusline
git: agent-statusline [main]
Claude Sonnet 4.6 │ CTX 0%
5h ┃░░░░░░░░░   9% →    04h 22m
7d █┃██░░░░░░  37% → 5d 08h 14m
↳ Claude/GPT: 5h ░░░░░   0% │ 7d ███░░  58%
```

**For GitHub Copilot CLI (`statusline-copilot.sh`)**
```
~/path/to/agent-statusline
git: agent-statusline [main]
Copilot │ CTX 0%
1m  ████┃░░░░░  53% → 15d 14h 11m (08/01 土 00:00)
```

## What it shows

| Line | Content |
|------|---------|
| 1 | Current directory path |
| 2 | Git repo name and branch (only inside a git repo) |
| 3+ | Agent specific usage and rate limits |

Colors change based on usage: green (< 50%) → yellow (50–79%) → red (≥ 80%)

**Ideal progress marker (`┃`)**
The progress bar includes a vertical bar marker (`┃`) that indicates your "ideal" usage pace based on the time remaining until your rate limits reset. If your current usage bar stays behind this marker, you are using the AI at a pace that will not hit the limits.

**Plan status icon (Claude Code only)**
Next to `CTX %`, a blue clock icon means you're still within your plan's rate limits. Once either the 5-hour or 7-day limit hits 100%, it switches to a red credit card icon along with the estimated dollar cost of usage since the limit was hit (via [ccusage](https://github.com/ccusage/ccusage)), indicating you're now drawing on pay-as-you-go usage credits. ccusage only reports the cost of the current 5-hour block, so the amount appears only once the 5-hour limit is reached; when only the 7-day limit is at 100%, the card icon is shown without an amount.

**Subagent rows (Claude Code only, `statusline-claude-subagent.sh`)**
Each subagent row in the agent panel below the prompt shows its type, description, the model and effort it actually runs on, and the elapsed time while it runs. The description is shortened to fit the width. A subagent that inherits the session's effort shows the effort it runs with.
```
● general-purpose  Statusline display test  Sonnet 5.5 low  9s
```

## Requirements

- macOS
- `jq`
- `bash`
- [`gh`](https://cli.github.com/), signed in with `gh auth login` (only for `statusline-copilot.sh`)
- [`bun`](https://bun.sh) (optional, powers the pay-as-you-go cost display via [ccusage](https://github.com/ccusage/ccusage))

Install `jq` if you haven't:
```bash
brew install jq
```

## Setup

### 1. Download

Download the latest `Source code (zip)` from the [Releases](https://github.com/noki1213/agent-statusline/releases) page and extract it to your preferred location.

*(For Git users: `git clone https://github.com/noki1213/agent-statusline.git`)*

Open your terminal, navigate to the extracted folder, and make the scripts executable:

```bash
cd path/to/agent-statusline
chmod +x statusline-claude.sh statusline-claude-subagent.sh statusline-agy.sh statusline-copilot.sh apply-claude-settings.sh apply-agy-settings.sh
```

### 2. Apply Settings to Agents

#### For Claude Code

Run the included setup script to automatically configure Claude Code:

```bash
./apply-claude-settings.sh
```

#### For Antigravity

Run the included setup script to automatically configure Antigravity:

```bash
./apply-agy-settings.sh
```

#### For GitHub Copilot CLI

Copilot CLI supports a custom `statusLine` command. Add the following to `~/.copilot/settings.json`, replacing the path with the location where you downloaded this repository:

```json
{
  "statusLine": {
    "type": "command",
    "command": "/path/to/agent-statusline/statusline-copilot.sh"
  }
}
```

The script reads the JSON supplied by Copilot CLI and fetches Premium request usage with `gh api`.

## Notes

- Claude Code and Antigravity supply rate limit info on stdin, so those scripts do not call any usage API. Copilot usage is fetched with `gh api` and cached for 5 minutes in `~/.cache/copilot-statusline/`.
- The scripts read no credentials themselves; `gh` uses its own sign-in.
- `statusline-agy.sh` loads a `.env` file next to it when one exists, for local environment variables.

## Tests

```bash
tests/run.sh
```

The scripts run against git repositories, caches and a clock set up in a temporary folder, and their output is compared with `tests/expected/`. After an intended change in the output, `UPDATE=1 tests/run.sh` rewrites the expected files.

## License

MIT License. See [LICENSE](LICENSE).

---

# 日本語ドキュメント

Claude Code、Antigravity、および GitHub Copilot CLI 向けのカスタムステータスラインスクリプトです。コンテキスト使用率・レートリミットのプログレスバー・git 情報などを表示します。

## プレビュー

**Claude Code の場合 (`statusline-claude.sh`)**
```
~/path/to/agent-statusline
git: agent-statusline [main]
Claude Sonnet 4.6 │ CTX 12% │ 
5h ┃██░░░░░░░░  24% →    03h 15m
7d █┃██░░░░░░  37% → 5d 08h 14m
```

**Antigravity の場合 (`statusline-agy.sh`)**
```
~/path/to/agent-statusline
git: agent-statusline [main]
Claude Sonnet 4.6 │ CTX 0%
5h ┃░░░░░░░░░   9% →    04h 22m
7d █┃██░░░░░░  37% → 5d 08h 14m
↳ Claude/GPT: 5h ░░░░░   0% │ 7d ███░░  58%
```

**GitHub Copilot CLI の場合 (`statusline-copilot.sh`)**
```
~/path/to/agent-statusline
git: agent-statusline [main]
Copilot │ CTX 0%
1m  ████┃░░░░░  53% → 15d 14h 11m (08/01 土 00:00)
```

## 表示内容

| 行 | 内容 |
|----|------|
| 1 | 現在のディレクトリパス |
| 2 | git リポジトリ名とブランチ名（git リポジトリ内のみ） |
| 3行目以降 | 各エージェント固有の使用率・レートリミット情報 |

使用率に応じて色が変わります：緑（50% 未満）→ 黄（50〜79%）→ 赤（80% 以上）

**理想進捗マーカー（`┃`）**
プログレスバーの中にある縦棒（`┃`）は、リセット時刻までの残り時間から逆算した「理想の消費ペース」を示しています。現在の使用量がこのマーカーより左側に収まっていれば、制限に引っかからないペースで使えています。

**プラン状態アイコン（Claude Code のみ）**
`CTX %`の右にある青い時計アイコンは、プランのレートリミット内であることを示します。5時間または7日間のいずれかが100%に到達すると、赤いクレジットカードのアイコンに切り替わり、上限に達してから使った分のおおよその金額（[ccusage](https://github.com/ccusage/ccusage) で算出）も一緒に表示され、従量課金のcredits消費中であることを示します。ccusage が出すのは今の5時間枠の金額だけなので、金額が出るのは5時間の上限に達したときだけです。7日間だけが100%のときは、金額なしでカードのアイコンだけを出します。

**サブエージェントの行（Claude Code のみ、`statusline-claude-subagent.sh`）**
入力欄の下のサブエージェント一覧の各行に、種類・説明・実際に使っているモデルと effort・動いている間の経過時間を出します。説明は幅に合わせて短くします。effort を指定せずメインのセッションから引き継いだサブエージェントにも、実際の effort を出します。
```
● general-purpose  Statusline display test  Sonnet 5.5 low  9s
```

## 必要なもの

- macOS
- `jq`
- `bash`
- [`gh`](https://cli.github.com/)（`gh auth login` でサインイン済み。`statusline-copilot.sh` だけで使う）
- [`bun`](https://bun.sh)（任意。従量課金時の金額表示（[ccusage](https://github.com/ccusage/ccusage)）に使用）

`jq` のインストール（未インストールの場合）:
```bash
brew install jq
```

## セットアップ

### 1. ダウンロード

[Releases ページ](https://github.com/noki1213/agent-statusline/releases) から最新の `Source code (zip)` をダウンロードし、好きな場所に解凍してください。

*（Git を使う場合: `git clone https://github.com/noki1213/agent-statusline.git`）*

ターミナルを開き、解凍したフォルダに移動して実行権限を付与します：

```bash
cd path/to/agent-statusline
chmod +x statusline-claude.sh statusline-claude-subagent.sh statusline-agy.sh statusline-copilot.sh apply-claude-settings.sh apply-agy-settings.sh
```

### 2. 各エージェントへの設定適用

#### Claude Code の場合

同梱されているセットアップスクリプトを実行するだけで、自動で設定が反映されます：

```bash
./apply-claude-settings.sh
```

#### Antigravity の場合

同梱されているセットアップスクリプトを実行するだけで、自動で設定が反映されます：

```bash
./apply-agy-settings.sh
```

#### GitHub Copilot CLI の場合

Copilot CLI はカスタム `statusLine` コマンドに対応しています。`~/.copilot/settings.json` に次の設定を追加し、パスをこのリポジトリを置いた場所に変更してください：

```json
{
  "statusLine": {
    "type": "command",
    "command": "/path/to/agent-statusline/statusline-copilot.sh"
  }
}
```

スクリプトは Copilot CLI から渡される JSON を読み取り、`gh api` で Premium リクエストの使用状況を取得します。

## 備考

- Claude Code と Antigravity のレートリミット情報は標準入力の JSON から読み取るため、使用量の API は呼びません。Copilot の使用状況は `gh api` で取得し、`~/.cache/copilot-statusline/` に5分間キャッシュします。
- スクリプト自身は認証情報を読みません。`gh` は自分のサインイン情報を使います。
- `statusline-agy.sh` は、同じフォルダに `.env` があれば読み込みます（手元の環境変数用）。

## テスト

```bash
tests/run.sh
```

一時フォルダに用意した git リポジトリ・キャッシュ・時刻でスクリプトを動かし、出力を `tests/expected/` と比べます。出力を意図して変えたときは、`UPDATE=1 tests/run.sh` で期待値を書き直します。

## ライセンス

MIT License です。[LICENSE](LICENSE) を参照してください。
