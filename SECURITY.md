# Security Policy

## Supported Versions

Security fixes are applied to Concerto 3 (`main` and the latest `3.x` release).

| Version | Supported |
| --- | --- |
| 3.x / `main` | Yes |
| 2.x | No (legacy, unmaintained) |

## Reporting a Vulnerability

Please **do not** open public GitHub issues for unpatched security vulnerabilities.

Instead, report vulnerabilities privately to the project maintainers:

- Submit a report through GitHub Private Vulnerability Reporting via the **Security → Advisories → Report a vulnerability** tab.

Please include:

- The affected version or commit SHA
- Clear reproduction steps or a minimal proof of concept
- Your assessment of the security impact and prerequisites

## Security Model & Intentional Behaviors (Working As Intended)

Several behaviors in Concerto are deliberate design choices for digital signage deployments and are frequently flagged by automated scanners. Please review these trust boundaries before reporting.

### Group Roles & Moderation Auto-Approval (`#2085`, `#2095`)

- Groups are created by System Administrators, and group memberships are managed exclusively by Group Administrators or System Administrators (users cannot self-join groups).
- Every member of a feed's group is a **trusted moderator** of that feed (see `SubmissionPolicy#moderate?`). Auto-approving submissions created by members of a feed's group lets feed owners publish their own content without going through moderation—for example, allowing a school administrator to post announcements directly without someone else having to approve them—reflecting their existing moderation role rather than a bypass.
- Non-member auto-approval on `RssFeed` and `RemoteFeed` was fixed in `#2085` / `#2095`; only system-user submissions and feed group members auto-approve.
- **Operator guidance:** Do not assign feeds to the `All Registered Users` group unless every registered user on the instance is trusted to publish to and moderate that feed.

### Private / Internal Network URLs in `RssFeed` and `RemoteFeed` (`#2002`, `#2096`)

- Concerto is frequently deployed on corporate, campus, and air-gapped intranet networks where RSS and Remote feeds legitimately fetch content and images from internal hostnames and private IP ranges (RFC 1918, loopback, etc.). Blocking private/internal addresses outright is not performed by default; this behavior is intentional (`#2002`).
- Existing guardrails (`#2096` and Pundit policies):
  - Creating a feed requires **Group Admin** permissions; editing an existing feed URL requires **Group Member** permissions.
  - Only absolute `http://` and `https://` URLs are accepted, and every redirect hop is re-validated against this requirement.
  - Requests enforce connection/read timeouts, a redirect hop limit (`MAX_REDIRECTS = 5`), streaming response byte-size caps, and `Nokogiri::XML { |c| c.nonet }` parsing for RSS feeds.
  - `RemoteFeed` URLs (which may contain API tokens) are hidden from users without edit permission (`#2084`, `#2095`). Please report any endpoint that exposes a `RemoteFeed` URL or token to unauthorized users.
- **Operator guidance:** In cloud environments that expose metadata services or internal HTTP admin endpoints, use network-level egress controls (firewall rules, proxy allowlists) and require IMDSv2 (or disable instance metadata access for the container).

### Unsanitized HTML in `RichText` on Unauthenticated Signage Players (`#1759`, `#2083`, `#2095`)

- Rendering HTML `RichText` (`render_as: "html"`) unsanitized on unauthenticated digital signage players (`/frontend/:id`) is an intentional feature (`#1759`, `#2083`) so operators can author custom signage layouts, styling, and dynamic widgets.
- Concerto applies three layers of defense:
  1. **Sanitized admin & moderation previews (`#2083`, `#2095`):** Admin and moderation views sanitize HTML previews with Rails' `sanitize` helper and display an active-HTML warning banner with an escaped, collapsible raw HTML source viewer so moderators can inspect content before approval.
  2. **Session-aware safe preview on the player:** Whenever a viewer requests player content (`/frontend/screens/:screen_id/fields/:field_id/content`) with an authenticated session (including Devise remember-me cookies), HTML `RichText` payloads are automatically sanitized server-side using Rails' `sanitize` helper. The player page (`/frontend/:id`) omits unused CSRF meta tags, sends `Vary: Cookie` (and `Cache-Control: private, no-store` for signed-in responses), and displays a dismissible signed-in preview notice. Plaintext `RichText` and unauthenticated kiosk playback are unaffected.
  3. **Deployment guidance:** Keep physical signage kiosks logged out of Concerto user accounts. When testing active HTML or scripts on a player screen, use a dedicated browser profile or a private/incognito window—do not load `/frontend/:id` while signed out and then sign into an administrator account in the same browser session.
