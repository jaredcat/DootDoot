<p align="center">
  <img alt="DootDoot" src="web/site/public/wordmark.png" width="420">
</p>

# DootDoot

Unofficial Flutter companion for [tududi](https://tududi.com).

<a href="https://play.google.com/store/apps/details?id=com.codekitties.dootdoot">
  <img alt="Get it on Google Play" src="https://play.google.com/intl/en_us/badges/static/images/badges/en_badge_web_generic.png" height="80">
</a>

Connect to **tududi Cloud** (`https://app.tududi.com`) or any self-hosted tududi instance. DootDoot is not affiliated with tududi or Chris Veleris — your data stays on *your* tududi server.

## Free vs Pro

This repository is the **free / community** client (open-core):

- Cloud / self-host connect, Today / Upcoming / Inbox
- Tasks, projects, areas, notes, search
- **One account**

**Pro** enhancements (calendar, goals, habits, boards, offline cache, widgets, unlimited accounts, IAP).

## Structure

```text
apps/mobile/              Free Flutter entrypoint
packages/dootdoot_app/    Shared UI shell
packages/pro_api/         Pro interfaces + free host (1-account cap)
packages/tududi_api/      Typed tududi REST client
packages/design/          Theme and shared UI tokens
docs/                     GitHub Pages redirects to dootdoot.dev legal pages
web/                      pnpm workspace for the site and links Worker
web/site/                 Marketing site for https://dootdoot.dev
web/workers/links/        App Links Worker for self-hosted entity URLs
```

Shareable entity links use `https://dootdoot.dev/{task|notes|project|area}/{uid}?host={tududiBaseUrl}`. If the app is not installed, the Worker redirects to that tududi server. Custom scheme fallback: `dootdoot://…`. See [`web/README.md`](web/README.md).

Android also declares `app.tududi.com` **without** App Link verification. Cloud links still open in the browser unless you turn them on: DootDoot → App info → Open by default → Add link / supported web addresses → enable `app.tududi.com`.

**Privacy policy:** <https://dootdoot.dev/privacy-policy>
**Terms of Service:** <https://dootdoot.dev/terms>

## Setup

```bash
git config core.hooksPath hooks
flutter pub get
cd apps/mobile && flutter run
```

Requires Flutter 3.47+ / Dart 3.13+.

Local pre-commit runs `dart format` and `flutter analyze --fatal-infos` on staged Dart. Skip with `SKIP_HOOKS=1`.

## License

Mozilla Public License 2.0 — see [LICENSE](LICENSE) and [NOTICE](NOTICE).
