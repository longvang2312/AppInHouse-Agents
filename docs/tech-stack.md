# 02 — Tech Stack Reference

> **Instructions**: Record exact versions of languages, frameworks, databases, and test runners (100% truthful to the codebase).

- **Language / Runtime**: `<e.g., .NET 10 LTS / Node 22 / Python 3.12>`
- **Backend Framework**: `<e.g., ASP.NET Core / NestJS / FastAPI>`
- **Frontend Framework**: `<e.g., Razor Pages / Next.js / React>`
- **Database & Cache**: `<e.g., PostgreSQL 17, Redis 7>`
- **Test Stack**: `<e.g., xUnit, Testcontainers, Playwright>`
- **CI/CD & Deployment**: `<e.g., GitHub Actions, Docker, Kubernetes>`

## Environment & Startup Readiness

> Write only what exists in the repository and was really run. Write `N/A` where something does not apply (e.g. a library has no dev server).

- **Runtime version pins**: `<e.g., .nvmrc: 22.11.0 / .python-version: 3.12 / global.json: 10.0.100>`
- **Docker / devcontainer**: `<e.g., docker-compose.yml, .devcontainer/devcontainer.json, or N/A>`
- **Install dependencies from scratch**: `<e.g., npm ci / dotnet restore / pip install -r requirements.txt>`
- **Start the dev server**: `<e.g., npm run dev>` (ready when: `<e.g., http://localhost:3000/health returns 200>`)

### Ready to Leave Template Mode?

Check all 4 before you replace `<Project Name>` in `project-overview.md`. No script checks this list:

- [ ] **(a) The environment runs from scratch**: in a fresh clone, the install and dev server commands above work without extra manual steps.
- [ ] **(b) At least 1 sample test passes**: `buildCommand` and `testCommand` are set in `.harness/config.json`, and `.harness/scripts/preflight.ps1 -Test` runs that test and prints `All tests passed`.
- [ ] **(c) Progress tracking works**: `.harness/scripts/status.ps1 -CheckProgress -Strict` passes. The file `.harness/state/progress.md` is generated: run `.harness/scripts/status.ps1 -UpdateProgress` instead of editing it.
- [ ] **(d) The first task is clear**: its goal, scope, and acceptance criteria are agreed with the user, and it exists as a `PENDING` task file in `.harness/state/tasks/`.
