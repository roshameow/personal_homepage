# roshameow — Projects & Notes

[Visit the website](https://blog.roshameow.com/) · [GitHub](https://github.com/roshameow)

Notes on quantitative research tools, software engineering, computer vision, graphics and personal projects.

## Selected projects

| Project | Focus |
| --- | --- |
| [QuantNight](https://github.com/roshameow/quantnight-frontend) | Desktop task management for quantitative research |
| [Pi Durable Subagents](https://github.com/roshameow/pi-subagent-durable) | Persistent background agent sessions and recovery |
| [Pi Desktop](https://github.com/roshameow/pi-session-viewer) | Browse and continue coding-agent sessions |
| [Field Operator Hints](https://github.com/roshameow/field-operator-hints) | VS Code completion and hover documentation for research DSLs |
| [LessonCap](https://github.com/roshameow/LessonCap) | Capture changing lecture slides and export PDF notes |

## Local preview

Install Ruby and Bundler, then run:

```bash
bundle install
bundle exec jekyll serve
```

The site is served at the root path (`baseurl` is empty), so the local preview is at `http://localhost:4000/`. Posts live under `docs/_posts/`; navigation and site settings are in `_data/` and `_config.yml`.

## Theme attribution

Based on Michael Rose's [So Simple Jekyll theme](https://github.com/mmistakes/so-simple-theme), used under its [MIT license](LICENSE). The theme has since been customized heavily and is maintained here directly; it no longer tracks or loads the upstream gem.
