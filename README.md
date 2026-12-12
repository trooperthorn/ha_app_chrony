# chrony app for Home Assistant (local NTP with logging)

A fork of the Home Assistant Community App
[hassio-addons/app-chrony](https://github.com/hassio-addons/app-chrony)
(v6.1.0) that logs chrony's sync status and its NTP clients, reports changes
as RFC 5424 syslog, and can redirect NTP on chosen host interfaces to itself.

[![Add repository][repo-badge]][repo-link]

- User documentation, options, the security rating and the rollback:
  [chrony/DOCS.md](chrony/DOCS.md)
- Design, security reasoning, decisions and open items:
  [docs/README.md](docs/README.md)
- Changes: [chrony/CHANGELOG.md](chrony/CHANGELOG.md)

The app is experimental until it has run on a live Home Assistant OS host.

## License

MIT, as upstream. See [LICENSE.md](LICENSE.md).

[repo-badge]: https://my.home-assistant.io/badges/supervisor_add_addon_repository.svg
[repo-link]: https://my.home-assistant.io/redirect/supervisor_add_addon_repository/?repository_url=https%3A%2F%2Fgithub.com%2Ftrooperthorn%2Fha_app_chrony
