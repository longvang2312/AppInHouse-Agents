# Rule 04 — Frontend & UI/UX Rules

1. **Design System Consistency**: Reuse existing design tokens (colors, typography, spacing) and shared components; avoid scattered inline styles.
2. **Responsive & Accessible**: Support Desktop and Mobile viewports; enforce semantic HTML, ARIA labels, keyboard focus states, and accessible color contrast.
3. **Frontend Security**: Never inject unsanitized raw HTML from user data (XSS defense); protect all state-changing forms/AJAX calls with Anti-Forgery/CSRF tokens.
4. **Visual & Behavioral Verification**: Verify loading, empty, and error states, and run UI E2E tests when available.
