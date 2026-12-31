FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends git stow zsh bash tmux ripgrep shellcheck curl ca-certificates python3 python3-yaml && rm -rf /var/lib/apt/lists/*
RUN useradd -m -s /usr/bin/zsh testuser
WORKDIR /dotfiles
COPY . .
RUN find scripts policy tests .githooks -type f -exec chmod +x {} + && chmod +x install.sh
RUN echo "=== zsh syntax ===" && (find packages/zsh \( -name '*.zsh' -o -name '.zshrc' -o -name '.zshenv' \) -print0 | xargs -0 -r -n1 zsh -n) && echo "OK"
RUN echo "=== bash syntax & shellcheck ===" && ./scripts/check-shell-syntax.sh
RUN echo "=== config formats ===" && python3 scripts/check-config-formats.py
RUN echo "=== Package integrity ===" && for pkg in packages/*/; do name=$(basename "$pkg"); [ "$name" = "manifests" ] && continue; count=$(find "$pkg" -type f | wc -l); echo "$name: $count"; [ "$count" -gt 0 ] || exit 1; done && echo "OK"
RUN mkdir -p /tmp/stow-test && echo "=== Stow dry-run ===" && for pkg in packages/*/; do name=$(basename "$pkg"); [ "$name" = "manifests" ] && continue; stow --simulate --target=/tmp/stow-test --dir=packages "$name" || exit 1; echo "  $name: OK"; done && echo "ALL PASSED"
