# Hướng dẫn cài đặt AppInHouse-Agents vào dự án

AppInHouse-Agents là bộ khung (harness) giúp nhiều AI agent và IDE cùng làm việc trên một repo theo chung một quy trình. Bạn clone template này về **một lần**, rồi dùng nó để cài vào từng dự án. Không viết code dự án trong thư mục template.

Trong hướng dẫn này, `D:\Tools\AppInHouse-Agents` là nơi đặt template và `D:\Projects\MyApp` là dự án của bạn. Hãy thay bằng đường dẫn thật.

## Cần có trước

- Git 2.28 trở lên.
- Windows PowerShell 5.1 (có sẵn trên Windows 10/11). Trên macOS/Linux, cài PowerShell 7 và thay `powershell -ExecutionPolicy Bypass -File` bằng `pwsh -File` trong mọi lệnh. Hook của Claude Code trong `.claude/settings.json` cũng gọi `powershell`, nên cần sửa thành `pwsh`.

## Bước 1: Clone template

```powershell
git clone https://github.com/longvang2312/AppInHouse-Agents.git D:\Tools\AppInHouse-Agents
```

## Bước 2: Chuẩn bị dự án

**Dự án đã có sẵn:** commit hoặc stash hết thay đổi, rồi tạo nhánh riêng để cài.

```powershell
cd D:\Projects\MyApp
git status
git switch -c chore/install-harness
```

**Dự án mới:** tạo repo và một commit đầu tiên, để có mốc quay lại khi cần.

```powershell
mkdir D:\Projects\MyApp
cd D:\Projects\MyApp
git init -b main
git commit --allow-empty -m "chore: initial commit"
git switch -c chore/install-harness
```

## Bước 3: Cài đặt

Xem trước. Lệnh này không ghi gì vào dự án:

```powershell
cd D:\Tools\AppInHouse-Agents
powershell -ExecutionPolicy Bypass -File scripts\install-harness.ps1 -Target D:\Projects\MyApp -DryRun
```

Nếu thấy ổn, chạy lại và bỏ `-DryRun`:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\install-harness.ps1 -Target D:\Projects\MyApp
```

Script sẽ hỏi bạn chọn chế độ push và merge:

| Chế độ | Sau khi bạn duyệt một task đã xong |
| :--- | :--- |
| `ask` (mặc định) | AI hỏi trước mỗi lần push và merge |
| `auto` | AI tự push, mở PR và merge khi CI đạt, không hỏi lại |

Muốn bỏ qua câu hỏi thì thêm `-Mode ask` hoặc `-Mode auto` vào lệnh. Ở cả hai chế độ, AI vẫn phải hỏi rõ trước khi sửa, và luôn hỏi trước khi force push, đẩy thẳng vào nhánh chính, sửa file CI, deploy production hoặc xóa dữ liệu.

`auto` cần CI chạy được trên GitHub. Nếu CI chưa bật hoặc đang tạm dừng, AI vẫn dừng lại hỏi bạn trước khi merge.

Script không ghi đè file có sẵn của bạn (riêng `.gitignore` được thêm vài dòng ở cuối) và không tự commit.

## Bước 4: Gộp file trùng (nếu có)

Nếu dự án đã có file trùng tên, ví dụ `CLAUDE.md`, script giữ file của bạn và đặt bản của harness ở `CLAUDE.md.harness-new`. Với mỗi file như vậy:

1. Chép phần cần thiết từ file `.harness-new` vào file của bạn. `CLAUDE.md`, `GEMINI.md`, `.windsurfrules` và `.github/copilot-instructions.md` phải có nhắc tới `AGENTS.md`. File trùng trong `.claude/agents/`, `.cursor/commands/` và `.github/prompts/` phải theo bản của harness, hoặc bạn đổi tên file của mình.
2. Xóa file `.harness-new`.

**Skill có sẵn** trong `.claude/skills/`, `.agents/skills/`, `.cursor/skills/` được giữ nguyên. Nếu trùng tên với skill của harness, script giữ bản của bạn và báo `[WARN]`; hãy đổi tên một trong hai.

**Handoff cũ** trong `docs/handoffs/` không có phần YAML ở đầu file sẽ được bỏ qua khi kiểm tra. Task nào còn đang làm thì thêm phần YAML theo `docs/handoffs/TASK-TEMPLATE.md`, vì handoff không có YAML không cho phép thay đổi code.

## Bước 5: Cấu hình dự án

Từ bước này, làm việc trong thư mục dự án (`cd D:\Projects\MyApp`).

**`harness.config.json`**: khai báo nhánh chính, chế độ push/merge (`releaseMode`), lệnh build và lệnh test. Ví dụ với .NET:

```json
{
  "mainBranch": "main",
  "releaseMode": "ask",
  "buildCommand": "dotnet build --no-incremental",
  "testCommand": "dotnet test --no-build",
  "extraHighRiskPatterns": []
}
```

**`.github/workflows/ci-pr.yml`**: tìm `PROJECT TOOLCHAIN` và thêm bước cài công cụ mà lệnh build/test cần, ví dụ `actions/setup-node`. Nếu nhánh chính không phải `main`, sửa cả dòng `branches:` trong file này và `base_ref` trong hai file mẫu ở `docs/handoffs/`.

**`.agent/knowledge/`**: điền mục tiêu, các module và tech stack của dự án.

> **Giữ nguyên chữ `<Project Name>` trong `01-project-overview.md` cho tới khi PR cài đặt đã merge.** Khi chữ này còn đó, harness ở chế độ Template Mode và chỉ cảnh báo khi PR chưa có handoff. Nếu thay bằng tên thật quá sớm, CI sẽ chặn chính PR cài đặt.

## Bước 6: Kiểm tra và commit

```powershell
powershell -ExecutionPolicy Bypass -File scripts\init.ps1
git add -A
git status
git commit -m "chore: install AI agent harness"
```

`init.ps1` phải kết thúc bằng `Workspace initialization complete.` Dòng `[TODO]` nhắc điền thông tin là bình thường ở bước này. Nhớ commit cả file `.harness-lock`, vì các lần cập nhật sau cần tới nó.

Push nhánh, mở PR vào nhánh chính và merge khi CI xanh.

## Bước 7: Bật kiểm soát đầy đủ

1. Trên GitHub, bật branch protection cho nhánh chính và bắt buộc check `Enforced Harness`. Nếu không bật, PR có CI đỏ vẫn merge được.
2. Trong task đầu tiên, thay `<Project Name>` bằng tên thật. Task này phải dùng `TASK-TEMPLATE.md` và có `.agent/knowledge/**` trong whitelist. Sau đó, mọi PR có thay đổi code đều cần handoff đã `APPROVED`.

Để bắt đầu, đặt tài liệu yêu cầu vào `01_Input/`. Đây là thư mục của bạn: thêm, sửa, xóa lúc nào cũng được, còn agent chỉ được đọc. Sau đó gọi `@arch` trong IDE của bạn. Cách làm việc hằng ngày nằm trong [docs/QUICKSTART.vi.md](docs/QUICKSTART.vi.md).

## Thành viên khác clone dự án về

Không cần template. Mỗi người chỉ chạy một lần trong thư mục dự án để tạo các thư mục skill cho IDE, vì chúng không được lưu trong Git:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\init.ps1
```

## Cập nhật harness về sau

```powershell
cd D:\Tools\AppInHouse-Agents
git pull
powershell -ExecutionPolicy Bypass -File scripts\install-harness.ps1 -Target D:\Projects\MyApp -DryRun
powershell -ExecutionPolicy Bypass -File scripts\install-harness.ps1 -Target D:\Projects\MyApp
```

File bạn đã sửa vẫn được giữ. Sau đó làm lại Bước 4 và Bước 6. PR cập nhật cần một handoff, whitelist mẫu có ở mục 8 của [docs/USAGE_GUIDE.md](docs/USAGE_GUIDE.md).

Cập nhật không đổi chế độ `ask`/`auto` đang dùng. Muốn đổi, sửa dòng `releaseMode` trong `harness.config.json`, hoặc thêm `-Mode` vào lệnh trên.

**Cập nhật từ bản 2.11.0 trở về trước:** danh sách file mỗi vai trò phải đọc nay nằm ở một chỗ, mục **Read First** trong `.agent/skills/<vai-trò>/SKILL.md`.

- 6 file quy tắc trùng lặp trong `.cursor/rules/` (01 đến 03) và `.github/instructions/` sẽ bị xóa, trừ file bạn đã sửa.
- Nếu bạn đã sửa `SKILL.md` của harness, 8 file `.claude/agents/`, lệnh của Cursor hoặc prompt của Copilot, `verify-adapters.ps1` sẽ báo lỗi cho tới khi bạn gộp bản mới: các file này chỉ trỏ tới `SKILL.md`, không ghi danh sách đọc riêng. Với file chính như `CLAUDE.md`, `GEMINI.md` thì chỉ cảnh báo. Quy tắc riêng của dự án nên để trong `.agent/rules/`.

**Cập nhật từ bản 2.10.0 trở về trước:** có thêm hai kiểm tra với handoff đang làm dở:

- **Không nhảy cóc trạng thái:** mỗi lần đổi trạng thái là một commit. Nếu bị báo `Status jump`, đặt lại trạng thái được nêu trong thông báo, commit, rồi đi tiếp từng bước.
- **Hai task đang làm không sửa chung file:** nếu bị báo `File conflict` với một task đã bỏ từ lâu, hãy chuyển task đó sang `CANCELLED` (kèm `closed_reason`) và commit trên nhánh của nó. Phiếu cũ đã merge khi còn ở `REVIEW_PASSED` không giữ file nên không cần sửa.

**Cập nhật từ bản 2.9.0 trở về trước:** quy tắc kiểm tra chặt hơn, nên handoff đang làm dở có thể bị báo lỗi:

- Whitelist kiểu `**` hoặc `**/*.cs`: ghi rõ thư mục, ví dụ `src/orders/**`.
- Task có rủi ro cao (database, đăng nhập, bảo mật, CI, file của harness) phải có `@sec` review: `reviewer: "@qa + @sec"`. PR cập nhật harness cũng thuộc loại này.
- Người review chỉ có thể là `@qa` hoặc `@sec`.
- Handoff mới thiếu dòng `requirements_confirmed`: thêm ngày bạn đã đồng ý.

Handoff đã xong và đã merge thì không bị ảnh hưởng.

**Cập nhật từ bản 2.8.0 trở về trước:** dự án chưa có dòng `releaseMode` được coi là `ask`. Nếu bạn đã sửa `.claude/settings.json`, khi gộp hãy bỏ 4 dòng `git push` / `git merge` trong `permissions.ask` và thêm hook `release-guard.ps1`; nếu giữ 4 dòng đó, Claude Code vẫn hỏi cả khi ở chế độ `auto`.

**Cập nhật từ bản 2.6.1 trở về trước:** `.gitignore` của dự án còn ba dòng `.agents/skills/`, `.claude/skills/`, `.cursor/skills/`. Nếu muốn commit skill riêng trong các thư mục này, hãy chạy `init.ps1` rồi xóa ba dòng đó.

## Hoàn tác

**Chưa commit:**

```powershell
cd D:\Projects\MyApp
git restore .
git clean -nd
git clean -fd
```

`git clean -nd` liệt kê các file sẽ bị xóa. Hãy xem kỹ trước khi chạy `git clean -fd`, vì lệnh đó xóa vĩnh viễn mọi file mới chưa commit, kể cả file do bạn tạo.

**Đã commit:** tìm mã commit bằng `git log --oneline`, rồi chạy `git revert <mã-commit>`.

## Lỗi thường gặp

| Thông báo | Cách xử lý |
| :--- | :--- |
| `The target repository has uncommitted changes` | Commit hoặc stash thay đổi trong dự án rồi chạy lại |
| `The template repository has uncommitted changes` | Có file bị sửa trong thư mục template. Bỏ hoặc commit thay đổi đó |
| `Target is not the root of a Git repository` | Trỏ `-Target` vào thư mục gốc của repo, hoặc chạy `git init` ở đó |
| `Target already has harness ..., newer than this checkout` | Template trên máy đã cũ, chạy `git pull` trong thư mục template |
| `does not reference expected contract pattern 'AGENTS\.md'` | File được nêu chưa nhắc tới `AGENTS.md`, xem lại Bước 4 |
| `buildCommand is not configured` | Điền `buildCommand` trong `harness.config.json` |
| `Diff has ... changed file(s) without any added or modified handoff` | PR thiếu handoff. Nếu đây là PR cài đặt, xem lưu ý về `<Project Name>` ở Bước 5 |
