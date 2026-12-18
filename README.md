# etc

My dotfiles. GNU stow symlinks them into `$HOME`.

## New machine

```bash
sudo apt install git
git clone https://github.com/k3-2o/etc ~/etc
cd ~/etc
./install.sh                  # ensure stow, back up, stow configs
./scripts/clis.sh             # install + verify tools from clis.txt
```

Everything else (packages, scripts, rules, decisions) lives in the
[design note](docs/design.md).
