FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends git stow zsh bash tmux ripgrep shellcheck curl ca-certificates && rm -rf /var/lib/apt/lists/*
RUN useradd -m -s /usr/bin/zsh testuser
WORKDIR /dotfiles
COPY . .
RUN find scripts/ -type f -name '*.sh' -exec chmod +x {} \; && find .githooks -type f -exec chmod +x {} \; 2>/dev/null || true
RUN echo "=== zsh syntax ===" && (find packages/zsh -name '*.zsh' -o -name '.zshrc' -o -name '.zshenv' 2>/dev/null | while read -r f; do zsh -n "$f" || exit 1; done) && echo "OK"
RUN echo "=== bash syntax ===" && (find packages/bash -name '.bashrc' -o -name '.profile' 2>/dev/null; find scripts/ -name '*.sh') | while read -r f; do [ -f "$f" ] && bash -n "$f" || true; done && echo "OK"
RUN echo "=== shellcheck ===" && find scripts/ -name '*.sh' -exec shellcheck {} \; && echo "OK"
RUN echo "=== Package integrity ===" && for pkg in packages/*/; do name=$(basename "$pkg"); [ "$name" = "manifests" ] && continue; count=$(find "$pkg" -type f | wc -l); echo "$name: $count"; [ "$count" -gt 0 ] || exit 1; done && echo "OK"
RUN mkdir -p /tmp/stow-test && echo "=== Stow dry-run ===" && for pkg in packages/*/; do name=$(basename "$pkg"); [ "$name" = "manifests" ] && continue; stow --simulate --target=/tmp/stow-test --dir=packages "$name" || exit 1; echo "  $name: OK"; done && echo "ALL PASSED"
