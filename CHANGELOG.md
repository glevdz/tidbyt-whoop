# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.0.0] - 2026-02-18

### Added

- Initial release
- Recovery ring with color coding (green >= 67%, yellow >= 34%, red < 34%)
- Sleep ring showing sleep performance percentage
- Strain ring showing daily strain as percentage of max (21)
- Scrolling stats marquee with recovery %, sleep duration, strain score, and HRV
- GitHub Actions workflow for hourly auto-refresh
- Automatic Whoop OAuth token refresh
- OAuth helper script for initial token setup
- Demo mode when no auth token is configured
- 5-minute cache for API responses
