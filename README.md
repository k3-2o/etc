# etc

My dotfiles. GNU stow symlinks them into `$HOME`.

## New machine

```bash
sudo apt install stow zsh git
git clone https://github.com/k3-2o/etc ~/etc
cd ~/etc
./scripts/install-clis.sh   # tools from clis.txt
./scripts/fetch-agentd.sh    # clone agent.d, wire pi extensions
./scripts/set-defaults.sh   # editor + terminal slots
./install.sh                # stow the configs
```

Everything else (packages, scripts, rules, decisions) lives in the
[design note](docs/design.md).