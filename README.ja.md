# orchestraude

[English](README.md) | 日本語

機能ひとつを、要件定義からレビュー済みのコードと更新済みのドキュメントまで進める Claude Code プラグインです。Claude Code のセッションがオーケストレーターになり、各工程（調査、設計、設計レビュー、計画、実装、レビュー）を役割ごとのサブエージェント（Opus 5.6 または Sonnet 5.6）に任せます。途中 4 か所で止まり、あなたの承認を待ちます。

![56 秒の紹介アニメーション。要件定義からレビュー済みのコードまでの流れと 4 回の承認を楽譜で描いている](assets/intro-ja.gif)

## 前提条件

- Claude Code、`git`、`jq`
- 30 日間のデータ保持が有効な組織またはワークスペース。Opus 5.6 と Fable 5.2 が必要とします。ゼロデータ保持（ZDR）では、Anthropic が許可した組織を除いてこれらへのリクエストがすべて 400 になり、Opus を使う役割が動きません。クラウドプラットフォーム経由で使う場合は、30 日間の保持を有効にする操作が必要なことがあります。Sonnet 5.6 にこの条件はありません
- macOS または Linux（bash 3.2 以降）
- 対象プロジェクトが git リポジトリであること。レビューのたびに作業ツリーのスナップショット同士を diff するためです
- 対象プロジェクトに `scripts/verify.sh` があること。lint、型チェック、ビルド、テストを実行し、カバレッジの要約を出力する実行ファイル 1 つです（実行権限が必要です）。新規リポジトリなどで存在しない場合は、必ず失敗する仮のスクリプトが置かれます。実際のチェック内容は設計で決め、計画の最初のタスクで書きます
- 対象プロジェクトにプロジェクトの規約を書いた `CLAUDE.md` があること。すべてのサブエージェントが読みます
- git のユーザー名とメールアドレス（`user.name` と `user.email`）が設定されていること。ゲートとタスクのたびにコミットするためです
- サブエージェントがファイルを編集し `scripts/verify.sh` を実行できる権限モードのセッションであること。implementer は作業ツリーを直接書き換えます

## インストール

このリポジトリはプラグインマーケットプレイスを兼ねています。Claude Code のセッションで次を実行します。

```
/plugin marketplace add sson0-er/orchestraude
/plugin install orchestraude@orchestraude
```

新しいバージョンは `/plugin marketplace update orchestraude` で取り込めます。削除するには `/plugin uninstall orchestraude@orchestraude` を実行します。

開発中は、そのセッションに限ってリポジトリを直接読み込むこともできます。

```
claude --plugin-dir /path/to/orchestraude
```

## 使い方

対象プロジェクトのルートで、Claude Code のセッションから実行します。

```
/orchestraude:orchestrate <feature-slug>
```

プラグインのスキルは必ずプラグイン名付きで呼び出すので、`/orchestrate` という短い形はありません。

ドキュメントは、プロジェクトの既存ドキュメントと同じ言語で書かれます。別の言語にしたい場合は、実行中のどの時点でも「ドキュメントは日本語で」のように伝えてください。指定した言語は要件定義に記録されます。既存のドキュメントが別の言語で書かれている場合は、元のファイルを書き換えずに `README.ja.md` のような別の版を作り、元のファイルからリンクします。

流れは次のとおりです。要件定義（対話）、調査、設計、設計レビュー、計画と進み、タスクごとに実装、verify ゲート、4 つの並列レビュー、回数に上限のある修正ループを回します。全タスクが終わると、セキュリティ監査と low 指摘のトリアージを行い、最後にドキュメントを更新します。要件定義の後、設計の後、計画の後、トリアージの後の 4 か所で止まり、明示的な承認を求めます。セキュリティ監査は、設計のコンポーネントごとに監査役を 1 つずつ立ててシステム全体を調べ、1 タスクの diff では見えない脆弱性を探します。high と medium の指摘は再現を試みてから出します。これらは自動では直しません。最後のゲートで、トリアージと一緒にどれを直すかを選びます。設計ゲートでは、承認する前に設計レビューの low 指摘を designer に直させることもできます。残したままにすると、コードのレビューで指摘として戻ってくることが多いです。

同じコマンドをもう一度実行すると、中断した機能の続きから再開します。新しいセッションからでも再開できます。`orchestraude-status` が `docs/orchestraude/<feature-slug>/` 配下のファイルから進み具合を読み取るためで、`gates.md` に記録された承認も含まれます。

節目ごとに、チェックアウト中のブランチへコミットします。ゲートを承認したとき、タスクがレビューを通ったとき、最後にドキュメントを更新したときの 3 種類で、それぞれ 1 コミットです。今のブランチに積みたくない場合は、始める前にブランチを作ってください。push はしません。ゲートのコミットには `docs/orchestraude/` 配下にあるその機能のファイルが入り、タスクのコミットにはそれに加えてタスクの変更が入ります。タスクが始まる前からあったあなたの変更は、ステージ済みかどうかにかかわらずコミットに含めません。ただし、タスクが同じファイルを編集した場合は、そのファイル全体がコミットされます。タスクの実行中にリポジトリ内で変わったファイルは、すべてそのタスクの変更として扱います。`.gitignore` に書かれていない未追跡ファイルも入るので、依存パッケージ、ビルドの出力、秘密情報は始める前に ignore しておいてください。コミットで新しく追加されたファイルはオーケストレーターにも表示され、履歴に入れるべきでないものがあればあなたに確認します。メッセージはプロジェクトのコミット規約に合わせ、どの工程のコミットかを `Orchestraude-Step: <feature-slug>/<step>` というトレーラーで示します。プロジェクトのコミットフックも実行されます。フックがコミットを拒否したときはタスクを完了にせず、オーケストレーターが implementer に修正させるか、あなたに確認します。スナップショットのファイルと verify のログは `docs/orchestraude/.gitignore` で除外しています。このファイルは編集できます。コミットされるファイルにはセキュリティの指摘も含まれます。ゲート 4 で直さないと決めた脆弱性の場所と再現手順も入るので、公開リポジトリへ push する前に確認してください。コードだけをコミットしたい場合は、プロジェクトの `.gitignore` に `docs/orchestraude` を追加してください。

各タスクは `implementer` サブエージェント 1 つが実装し、修正のたびに同じエージェントを続けて使います。そのため、自分が書いた実装の文脈を持ったまま修正できます。オーケストレーターは成果物を読みません。次の手順は、終了コード、各 findings ファイルの件数行、サブエージェントの短い最終メッセージから決めます。こうすることで、長い機能でもセッションのコンテキストを使い切りません。

サブエージェントは、あなたとオーケストレーターの会話を見ていません。自分のタスクと機能のファイルだけを読んで動きます。実行中にあなたが出した指示、決めたこと、既知の問題とその対応先など、ほかにも伝える必要があることは、オーケストレーターが `docs/orchestraude/<feature-slug>/notes.md` に 1 行ずつ書き、すべてのサブエージェントが作業の前に読みます。このファイルには自分で行を足すこともできます。

承認した計画は、タスクの実行中にも変えられます。オーケストレーターに、タスクの追加か、まだ完了していないタスクの修正を頼んでください。planner が計画を変更し、タスク表のうち追加または変更された行が表示されます。追加したタスクの ID は、その直前に実行するタスクの番号に英字を付けたもの（`05a-<name>`）です。既存のタスクの番号は変わりません。完了済みのタスクは修正しません。その結果を変える必要があるときは、新しいタスクとして追加します。追加したタスクを実行するのは、早くても実行中のタスクの後です。途中に別のタスクを挟むと、その変更が実行中のタスクのレビューに、そのタスク自身の変更として表れるためです。要件が増える依頼は、先に designer が設計へ反映し、そのあとでタスクにします。タスクのスコープ内では直せない問題が見つかったときは、オーケストレーターのほうから計画の変更を提案し、変更する前にあなたに確認します。タスクの削除には対応していません。

## 構成

| パス | 役割 |
|---|---|
| `scripts/orchestraude-preflight` | 作業を始める前に前提条件（jq、git リポジトリ、チェックアウト中のブランチ、git のユーザー名とメールアドレス、verify スクリプトがあれば実行できること）を確認します |
| `scripts/orchestraude-status` | 機能のファイルから次の手順を表示します。開始、再開、現在地の確認に使います |
| `scripts/orchestraude-verify` | verify ゲート。対象プロジェクトの `scripts/verify.sh` を実行してログを残します |
| `scripts/orchestraude-report-check` | implementer のレポートをスキーマで検証し、ステータスを表示します |
| `scripts/orchestraude-report-clear` | implementer を再実行する前に古いレポートを消します。レポートを書かずに終わった実行を見逃さないためです。`rm` を使わずコマンドにしているのは、`rm` のたびに確認を求めるセッションでも止まらないようにするためです |
| `scripts/orchestraude-task` | タスクファイルの記録を管理します。タスクを完了にするか、修正回数を数えて（5 回でユーザーの判断を仰ぎます）History に記録します |
| `scripts/orchestraude-commit` | 終わった工程をコミットします。対象は、ゲート通過後の機能のファイル、完了にするタスクの変更、最後のドキュメント更新です。それ以外のあなたの変更とステージの内容には触れません。コミットが拒否されたタスクは未完了のまま残ります |
| `scripts/orchestraude-round` | タスクの次のレビューラウンドと、その残り（新しいラウンド、まだ書いていないレビュアー、レビュー済みで未マージ）をファイルから求めて表示します。再開したタスクがラウンドを繰り返したり飛ばしたりしないようにするためです |
| `scripts/orchestraude-findings-merge` | レビューの指摘をまとめ、重大度のしきい値で絞り込みます |
| `scripts/orchestraude-findings-history` | タスクの指摘履歴に追記します。追記するのは、ラウンドごとにまとめた指摘と、修正後に implementer が書いた要約です。履歴は次のラウンド以降のレビュアーが読みます。同じラウンドを記録するのは一度だけです。`orchestraude-round` が、その見出しを「このラウンドを implementer に渡した」という印として読むためです |
| `scripts/orchestraude-findings-triage` | 機能の全タスクに残った low 指摘を、トリアージエージェントが分類する前に決まった手順でまとめます。別々のレビュアーが同じ箇所に出した指摘は統合せず関連付けるので、どれも失われません |
| `scripts/orchestraude-init` | 対象プロジェクトに `docs/orchestraude/` の構成を作ります。verify スクリプトがないプロジェクトには、必ず失敗する仮の `scripts/verify.sh` を置きます |
| `scripts/orchestraude-snapshot` | 作業ツリーをコミットオブジェクトとして保存します。これにより、各レビューラウンドはタスクの変更（1 回目）または修正（2 回目以降）だけを diff します |
| `agents/` | researcher、designer、design-reviewer、planner、implementer、reviewer-{quality,security,spec,tests}、security-auditor、triage、doc-writer |
| `skills/` | orchestrate（全体の流れ）、orchestrate-fable（設計系の役割を Fable 5.2 で動かす同じ流れ）、orchestrate-super（すべての役割を 1 段上のモデルで動かす同じ流れ）、define-requirements（対話）、record-evidence（記録のルール）、review-rules（4 つのレビュアーとセキュリティ監査が共有する指摘の形式、重大度の基準、2 回目以降のレビュー方法）、human-facing-output（README、changelog、ドキュメント、UI の文言など人が読むもののルール。ドキュメントの言語と日本語の書き方も含みます。implementer と doc-writer が読み込みます） |
| `templates/` | 成果物のテンプレート |
| `schemas/` | 指摘とレポートの JSON Schema |

コマンドは `scripts/` に置き、スキルからパスを指定して実行します。Claude Code が PATH に追加する `bin/` に置いていないのは、トップレベルに `bin/` があるプラグインを claude.ai がインストールできないためです。

成果物は対象プロジェクトの `docs/orchestraude/` 配下に置かれます。evidence（記録した外部の事実）と decision（記録した設計上の判断）は、機能をまたいで蓄積されます。

## モデル

間違いが後のすべてのタスクに響く役割は Opus で、決まった手順を大量にこなす役割は Sonnet で動かします。仕様レビューとセキュリティレビューは implementer とは別のモデルを使うので、implementer と同じ見落としをしにくくなります。オーケストレーター自体は、セッションで使っているモデルで動きます。

| エージェント | モデル | effort |
|---|---|---|
| designer, design-reviewer, planner | `claude-opus-5-6` | high |
| reviewer-spec, reviewer-security, security-auditor | `claude-opus-5-6` | high |
| triage | `claude-opus-5-6` | medium |
| implementer | `claude-sonnet-5-6` | high |
| reviewer-quality | `claude-sonnet-5-6` | medium |
| researcher, reviewer-tests | `claude-sonnet-5-6` | medium |
| doc-writer | `claude-sonnet-5-6` | low |

各エージェントのモデルと effort はそれぞれの frontmatter で設定しています。この表の内容は `tests/test_frontmatter.sh` で固定しています。

### Fable 版と super 版

同じ流れを別のモデルで動かすコマンドが 2 つあります。どちらも各役割の effort は変えません。開始できるのはユーザーだけで、Claude が自分で選ぶことはありません。

```
/orchestraude:orchestrate-fable <feature-slug>
```

designer、design-reviewer、planner だけを、Opus 5.6 の代わりに Fable 5.2 で動かします。ほかの役割は表のとおりのモデルです。

```
/orchestraude:orchestrate-super <feature-slug>
```

すべての役割を 1 段上のモデルで動かします。表で Opus 5.6 の役割は Fable 5.2 に、Sonnet 5.6 の役割は Opus 5.6 に替わります。Sonnet で動く役割がなくなるため、3 つのコマンドのうち費用が最も高くなります。

選んだ版は `docs/orchestraude/<feature-slug>/variant` に保存され、その機能が終わるまで有効です。`/orchestraude:orchestrate` で再開しても引き継がれ、もう一方の版のコマンドを実行すると置き換わります。表のモデルに戻すにはこのファイルを削除します。以前の版の Fable コマンドで始めた機能では、同じディレクトリの `design-model` に記録されています。`variant` がないときはこちらが読まれるので、`design-model` も削除してください。

どちらのコマンドも、モデルを固定の ID ではなく Claude Code のエイリアス（`fable`、`opus`）で指定します。エイリアスの指すバージョンが変わると、これらの役割のモデルも変わります。

## テスト

```
bash tests/run.sh
```

`git` と `jq` のほかに必要なものはありません。GitHub Actions が `main` への push とすべてのプルリクエストで、macOS と Linux 上でテストを実行します。
Docker を使って Linux で同じテストを実行するには次のようにします。

```
docker run --rm -v "$PWD":/w -w /w alpine:3 sh -c 'apk add -q bash jq git && bash tests/run.sh'
```
