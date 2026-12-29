# Hướng dẫn nhanh: code một dự án với AI agent

Dành cho người làm việc hằng ngày trong một dự án **đã cài** harness này. Nếu dự án chưa cài, xem [hướng dẫn cài đặt](https://github.com/longvang2312/AppInHouse-Agents/blob/main/INSTALL.md) trước.

Bạn ra yêu cầu và quyết định. Agent lập kế hoạch, viết code và review. Mỗi việc cần làm là một **task**, được ghi trong một file **handoff** ở `docs/handoffs/`: mục tiêu, các file được phép sửa (whitelist), tiêu chí hoàn thành và kết quả review.

## Bắt đầu một phiên làm việc

Mở thư mục dự án trong IDE (không phải thư mục template) và gõ vào khung chat:

> Đọc AGENTS.md và PROGRESS.md, cho tôi biết đang làm tới đâu.

Muốn tự xem trạng thái các task:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\handoff-status.ps1
```

Hãy mở đúng thư mục dự án, không mở thư mục cha chứa nhiều dự án. Nếu mở thư mục cha, AI có thể không đọc `AGENTS.md`, và các chốt chặn của Claude Code không chạy.

## Cách đơn giản nhất: nói điều bạn muốn

Bạn không cần nhớ lệnh nào. Gõ một câu bình thường, AI sẽ hỏi lại cho rõ, tóm tắt, chờ bạn đồng ý rồi mới làm:

> **Bạn:** Tôi muốn xuất danh sách đơn hàng ra Excel.
>
> **AI:** Tôi đã xem trang Đơn hàng. Cần bạn chốt 3 điểm:
> 1. Xuất những đơn nào? a) Theo bộ lọc đang chọn *(đề xuất)* b) Tất cả
> 2. Ai được xuất? a) Chỉ quản lý *(đề xuất)* b) Mọi người xem được trang
> 3. Có xuất số điện thoại khách không? a) Không *(đề xuất)* b) Có
>
> **Bạn:** 1a, 2a, 3b
>
> **AI:** Tóm tắt:
> - Mục tiêu: quản lý tải danh sách đơn hàng để đối soát.
> - Sẽ làm: nút Xuất Excel theo bộ lọc, có cột số điện thoại, chỉ quản lý thấy nút.
> - Không làm: xuất PDF, gửi email tự động.
> - Xong khi: file tải về đúng số đơn đang lọc; nhân viên thường gọi trực tiếp cũng bị từ chối.
> - Tự quyết: tối đa 10.000 dòng mỗi lần để tránh treo máy.
> - Cách làm: 1 task, làn STANDARD vì có phân quyền.
>
> Tôi bắt đầu nhé?
>
> **Bạn:** ok

Trước chữ "ok" đó, AI không được tạo hay sửa file nào. Sau đó AI tự lập kế hoạch, viết code, test và review. AI chỉ dừng lại hỏi khi:

- có việc phát sinh ngoài phần đã tóm tắt, hoặc 3 vòng review vẫn chưa đạt;
- sắp ký duyệt, deploy hoặc xóa dữ liệu;
- sắp push hoặc merge, nếu dự án ở chế độ `ask` (mặc định). Ở chế độ `auto`, sau khi bạn duyệt task, AI tự push, mở PR và merge khi CI đạt.

Đổi chế độ bằng dòng `releaseMode` trong `harness.config.json`.

Muốn đổi ý lúc tóm tắt thì cứ nói, AI sẽ tóm tắt lại. Muốn nhanh thì trả lời "theo đề xuất". Nếu AI làm luôn mà chưa hỏi, gõ: `Dừng lại, làm theo .agent/workflows/00-request-intake.md.`

### AI phân biệt câu bạn gõ thế nào

| Bạn gõ | AI làm |
| :--- | :--- |
| Hỏi về dự án: "TASK-001 tới đâu rồi?", "Có xuất Excel được không?" | Đọc dự án rồi trả lời, không sửa gì |
| Muốn thay đổi: "Tôi muốn xuất Excel" | Hỏi rõ, tóm tắt, chờ bạn đồng ý rồi làm |
| Việc của nhiều dự án: "Dọn các worktree cũ" | Liệt kê sẽ đụng dự án, thư mục nào, chờ bạn đồng ý |
| Việc của dự án khác: "Sửa bên Platform" | Xác nhận đúng dự án, đọc quy tắc của dự án đó rồi mới làm |
| Chuyện ngoài luồng: "DryRun là gì?" | Trả lời luôn, không tạo handoff |
| Không rõ dự án nào: "Sửa lỗi đăng nhập" | Hỏi bạn muốn làm ở dự án nào |

Hỏi chen ngang lúc AI đang làm task cũng được: AI trả lời rồi làm tiếp. Bản tóm tắt luôn ghi tên dự án, nên hãy nhìn dòng đó trước khi nói "ok".

Đây là quy tắc AI phải theo, không phải khóa tuyệt đối. Riêng Claude Code có thêm một chốt: nếu AI đã sửa code mà thiếu nhánh riêng, thiếu handoff hoặc tự chấm bài mình, nó bị giữ lại để làm tiếp, tối đa 3 lần rồi báo cho bạn phần còn thiếu. Muốn chắc hơn, mở phiên ở chế độ chỉ lập kế hoạch (Plan mode trong Claude Code), khi đó AI chỉ được đọc cho tới khi bạn duyệt.

Phần dưới là cách tự điều khiển từng bước.

## Làm một tính năng: 5 bước

Ví dụ dưới đây làm chức năng đăng nhập, task `TASK-001`. Các dòng trích dẫn là câu bạn gõ cho AI.

### Bước 1: Đưa yêu cầu

Tạo file `01_Input/dang-nhap.md` và viết bằng lời thường những gì bạn muốn: ai dùng, làm được gì, trường hợp nào phải báo lỗi. Có tài liệu, ảnh hay file mẫu thì bỏ chung vào `01_Input/`, rồi commit.

Đây là thư mục của bạn, thêm, sửa, xóa lúc nào cũng được. Agent chỉ được đọc.

### Bước 2: Lập kế hoạch

Tạo nhánh `plan/dang-nhap`, rồi gõ:

> @arch Đọc 01_Input/dang-nhap.md, lập kế hoạch trong 02_Process/plans/ và tạo handoff TASK-001.

Đọc lại handoff và kiểm tra ba điểm:

- Mục tiêu có đúng ý bạn không.
- Whitelist có đủ file cần sửa không, kể cả `README.md` nếu cách cài đặt hoặc cấu hình thay đổi.
- Tiêu chí hoàn thành có đủ rõ để kiểm tra không.

Ổn thì mở PR và merge riêng phần kế hoạch vào nhánh chính. Đừng để chung với code, vì CI sẽ báo file kế hoạch nằm ngoài whitelist.

### Bước 3: Viết code

Tạo nhánh mới từ nhánh chính, ví dụ `feat/dang-nhap`, rồi gõ:

> @be Làm TASK-001 đúng whitelist, chạy test, commit rồi chuyển sang READY_FOR_REVIEW.

Dùng `@fe` cho giao diện và `@db` cho database.

### Bước 4: Review

Bên viết code không được tự chấm bài mình. Có 2 cách:

- **Công cụ có subagent** (AI phụ do AI chính gọi ra, chạy riêng và không thấy cuộc chat của bên viết code): gõ câu dưới đây ngay trong phiên đang làm. Xem công cụ của bạn có subagent không trong [bảng này](compatibility/IDE-ADAPTER-MATRIX.md). Mới chạy thử với Claude Code; các công cụ khác chỉ dựa theo tài liệu của hãng.

> Giao một subagent mới đóng vai @qa và @sec review độc lập TASK-001 theo docs/roles/CODE_REVIEWER.md. Subagent phải đọc AGENTS.md, SKILL.md của 2 vai và mọi file trong mục Read First. Không sửa code.

- **Công cụ không có subagent**: mở phiên chat mới hoặc dùng một AI khác, rồi gõ:

> @qa @sec Review độc lập TASK-001 theo docs/roles/CODE_REVIEWER.md.

"Không sửa code" là lời dặn, không phải khóa. Script kiểm tra chỉ bắt được một phần: reviewer sửa code rồi ghi luôn commit mới vào handoff thì vẫn qua. Vì vậy sau khi review, hãy kiểm tra 2 việc:

1. `git status --short`: không còn file nào đang sửa dở.
2. `git log --stat` (commit mới nhất nằm trên cùng): chỉ xem các commit nằm **phía trên** commit chuyển sang `READY_FOR_REVIEW` gần nhất. Đó là commit của reviewer, chỉ được có file handoff. Commit code nằm phía dưới là của bên viết code, không tính.

Reviewer có sửa file khác thì không nhận kết quả đó: giao người viết code xem lại rồi review lại.

| Kết quả | Việc tiếp theo |
| :--- | :--- |
| `REVIEW_PASSED` | Sang Bước 5 |
| `CHANGES_REQUESTED` | Quay lại Bước 3: `@be Sửa các lỗi review của TASK-001.` Sau đó review lại |
| `BLOCKED_RESCOPE` | Đã qua 3 vòng mà chưa đạt. Dừng hẳn, không review vòng 4. Xem mục ngay bên dưới |

**Khi 3 vòng review vẫn chưa đạt**, thường là yêu cầu hoặc cách làm có vấn đề, sửa thêm cũng khó đạt. Gõ:

> @arch TASK-001 bị BLOCKED_RESCOPE. Giải thích vì sao từng vòng không đạt, cùng tôi xem lại yêu cầu và cách làm, rồi đưa ra các lựa chọn.

Sau khi bạn chọn hướng và đồng ý bản tóm tắt mới:

- Làm lại theo hướng khác: AI tạo handoff mới (ví dụ `TASK-002`), đếm vòng review lại từ đầu, và đóng `TASK-001` với trạng thái `FAILED`.
- Không làm nữa: AI đóng `TASK-001` với trạng thái `CANCELLED`.

Handoff đã đóng được giữ lại để tra cứu, không dùng để sửa code nữa.

Sau khi review đạt, đừng sửa code hay `README.md` nữa. Nếu sửa thì phải test và review lại. Riêng việc merge nhánh chính vào nhánh task (không dùng rebase) thì không cần review lại, trừ khi nhánh chính cũng đổi đúng file của task: lúc đó phải test và review lại, kể cả khi Git tự gộp được.

### Bước 5: Duyệt và merge

Tự chạy thử tính năng. Đúng ý bạn thì gõ lần lượt:

> @doc Cập nhật PROGRESS.md.

> @arch Kiểm tra tiêu chí và ký APPROVED cho TASK-001, rồi commit.

> @ops Chạy preflight, push nhánh và mở PR.

CI xanh thì merge, rồi sang task tiếp theo. Ở chế độ `auto`, `@ops` tự merge khi CI xanh.

## Việc nhỏ: đi đường tắt

Dùng cho sửa chữ, CSS hoặc lỗi nhỏ, **tối đa 3 file**. Bỏ qua Bước 1 và 2, thay bằng:

> @arch Tạo MINI-TASK sửa màu nút Lưu.

Sau đó làm tiếp Bước 3, 4 và 5.

Không được đi đường tắt nếu đụng tới database, đăng nhập và phân quyền, bảo mật, CI/CD hoặc file của harness. Script kiểm tra sẽ từ chối.

## Giao cả task một lần bằng goal

Thay vì ra lệnh từng bước, bạn có thể giao một goal: AI tự lập kế hoạch, viết code và review, bạn chỉ trả lời khi được hỏi và duyệt ở cuối. Cách này hợp với task có yêu cầu rõ ràng. Việc lớn hoặc còn mơ hồ thì nên duyệt kế hoạch trước (Bước 2), rồi mới dùng goal.

1. Viết yêu cầu vào `01_Input/dang-nhap.md`, commit, rồi tạo nhánh `feat/dang-nhap`.
2. Cho phép AI tự chạy lệnh (trong Claude Code là auto mode), nếu không nó vẫn dừng lại hỏi quyền.
3. Dán nội dung sau, thay tên file và mã task:

```text
/goal Hoàn thành TASK-001 theo yêu cầu trong 01_Input/dang-nhap.md, đúng quy trình AGENTS.md:
1. Đóng vai @arch: lập kế hoạch trong 02_Process/plans/ và tạo handoff TASK-001. Whitelist phải gồm cả file kế hoạch này.
2. Đóng vai @be/@fe/@db: viết code và test đúng whitelist, commit, chuyển sang READY_FOR_REVIEW.
3. Giao một subagent mới đóng vai @qa và @sec review độc lập theo docs/roles/CODE_REVIEWER.md. Subagent phải đọc AGENTS.md, SKILL.md của 2 vai và mọi file trong mục Read First, không sửa code. Không tự review. Có lỗi thì sửa rồi giao một subagent mới khác review lại, tối đa 3 vòng.
Đạt khi: handoff có status REVIEW_PASSED, và đã in ra kết quả exit 0 của "preflight.ps1 -Test" và "validate-handoff.ps1 -CheckGitDiff -CheckCommit".
Dừng ngay và báo lại nếu: status là BLOCKED_RESCOPE, yêu cầu chưa rõ cần tôi quyết định, hoặc đã qua 30 lượt.
Không được: ghi vào 01_Input/, ký APPROVED, push, merge, hạ tiêu chí hoặc bỏ test để cho qua.
```

4. Khi goal xong, kiểm tra commit của reviewer như ở Bước 4, rồi làm Bước 5: chạy thử, ký duyệt, mở PR. Nếu chưa ưng, nói trước khi ký duyệt để AI sửa và review lại.

Mỗi goal chỉ làm một task trên một nhánh. Goal chạy nhiều lượt liên tục nên tốn token hơn cách làm từng bước.

### Lệnh ở từng công cụ

| Công cụ | Cách giao |
| :--- | :--- |
| Claude Code | `/goal <nội dung>`. Xem tiến độ bằng `/goal`, hủy bằng `/goal clear`. Nếu extension trong IDE không nhận lệnh, chạy `claude` trong terminal |
| Codex | `/goal <nội dung>`, từ bản 0.128.0. Không thấy lệnh thì chạy `codex features enable goals` |
| Antigravity | `/goal <nội dung>` |
| Cursor | `/goal <nội dung>`. Nên theo dõi, vì có người dùng báo goal chạy nhiều giờ không dừng |
| GitHub Copilot CLI | Bấm `Shift+Tab` tới chế độ autopilot, rồi dán nội dung, bỏ chữ `/goal` |
| Công cụ khác | Dán nội dung như câu chat thường, bỏ chữ `/goal`. AI dừng giữa chừng thì gõ "làm tiếp" |

Nếu công cụ của bạn không có subagent, đổi hai dòng sau rồi tự làm Bước 4 bằng phiên chat mới:

```text
3. Dừng ở READY_FOR_REVIEW và báo tôi. Không tự review code của mình.
Đạt khi: handoff có status READY_FOR_REVIEW, và đã in ra kết quả exit 0 của "preflight.ps1 -Test" và "validate-handoff.ps1 -CheckGitDiff -CheckCommit".
```

### Dùng nhiều AI cho một task

Goal không chuyển được giữa các công cụ, nhưng tiến độ nằm trong file handoff nên AI khác mở repo ra là làm tiếp được. Ví dụ: Codex viết code tới `READY_FOR_REVIEW`, sau đó Claude Code review trên cùng nhánh. Người viết và người chấm khác nhau nên review khách quan hơn.

Đừng để hai AI cùng sửa một thư mục cùng lúc. Chờ AI này xong và commit rồi mới sang AI kia.

## Gọi ai khi nào

| Gõ | Để làm gì |
| :--- | :--- |
| `@arch` | Phân tích yêu cầu, lập kế hoạch, tạo handoff, ký duyệt task |
| `@be` | Viết logic, API và test |
| `@fe` | Làm giao diện |
| `@db` | Thiết kế database, migration |
| `@qa` | Review độc lập, không sửa code |
| `@sec` | Kiểm tra bảo mật |
| `@doc` | Cập nhật tài liệu |
| `@ops` | Kiểm tra lần cuối, push, mở PR |

## Task đầu tiên của dự án

Nhờ `@arch` đưa thêm `.agent/knowledge/**` vào whitelist của task đầu tiên, và yêu cầu người làm thay `<Project Name>` trong `.agent/knowledge/01-project-overview.md` bằng tên thật. Từ lúc đó, mọi PR có thay đổi code đều phải có handoff đã `APPROVED`.

## AI thiếu công cụ thì sao

AI chỉ được dùng công cụ có thật trên máy. Thiếu gì, AI phải dừng lại và nói rõ: thiếu gì, để làm gì, lệnh cài và ảnh hưởng tới máy hay dự án. Bạn đồng ý thì mới cài. Riêng Claude Code còn hiện hộp xác nhận khi chạy lệnh cài đặt.

Phần nào không kiểm tra được sẽ ghi `NOT VERIFIED` và tiêu chí đó chưa được tính là đạt.

## Đang làm dở mà mất phiên chat thì sao

Không mất gì đã commit. Mỗi lần đổi trạng thái là một commit, nên mở phiên mới và gõ:

```text
Đọc AGENTS.md, chạy scripts/handoff-status.ps1 rồi làm tiếp TASK-001.
```

Nếu hai task đang làm cùng sửa một file, task bắt đầu sau sẽ bị chặn (`File conflict`). Hãy làm xong task trước, hoặc bảo `@arch` chia lại phạm vi.

## Mẹo

- Mỗi lần chỉ làm một task. Task nhỏ thì review nhanh và ít lỗi hơn.
- Yêu cầu càng cụ thể, kết quả càng đúng. Nên kèm ví dụ dữ liệu vào và kết quả mong muốn.
- AI làm lệch phạm vi thì nhắc: `Chỉ sửa file trong whitelist của TASK-001.`
- Commit tài liệu trong `01_Input/` ngay sau khi thêm, để luôn lấy lại được.

Chi tiết về các script và cấu hình nằm trong [USAGE_GUIDE.md](USAGE_GUIDE.md).
