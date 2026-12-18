# etc

My dotfiles. GNU stow symlinks them into `$HOME`.

## New machine

```bash
sudo apt install git
git clone https://github.com/k3-2o/etc ~/etc
cd ~/etc
./install.sh                  # ensure stow, back up, stow configs
./scripts/install-clis.sh     # tools from clis.txt
./scripts/check-symlinks.sh   # verify symlinks
```

Everything else (packages, scripts, rules, decisions) lives in the
[design note](docs/design.md).
