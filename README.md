# system-flakes — [NixOS-WSL]/[Home Manger] configuration

This project is based on the [`flake-parts`]' [`ez-configs`] module, with binary caching supported by [Cachix].

## Custom commands

To push a specific version of the flake inputs to the cache, run this command on the root of a local checkout of this repository:

```shell
flake-archive | cachix-cache push
```

## Useful commands

### `nix flake show`

Show the outpus provided by a flake.

Variants:

- `nix flake show . --no-pure-eval`
- `nix flake show 'github:nix-community/NixOS-WSL'`
- `nix flake show 'github:karaolidis/NixOS-WSL/wl-clipboard-wsl'`
- `nix flake show 'github:nixos/nixpkgs/nixpkgs-unstable'`

### `nix run`

Run a Nix application.

Variants:

- `nix run 'github:nixos/nixpkgs/nixpkgs-unstable#jq'`

### `glxinfo -B`

Variants:

- `nix run 'github:nixos/nixpkgs/nixpkgs-unstable#jq'`
- `GALLIUM_DRIVER=d3d12 MESA_D3D12_DEFAULT_ADAPTER_NAME=NVIDIA glxinfo -B | grep "OpenGL renderer"`

### `vulkaninfo`

Variants:

- `vulkaninfo --summary`

### Garbage collecting

```sh > text $
nix-collect-garbage --delete-old 2>&1 | tail -n 10
```

<!-- BEGIN mdsh -->
```text
deleting '/nix/store/rhgz9j8szbpknzzjd87nsjxbfrahq5zx-object-0.37.3'
deleting '/nix/store/jqqy0mrih09f71l65akcdk4am0mjvrld-crate-accesskit_unix-0.22.1.tar.gz.drv'
deleting '/nix/store/dlhcn8cfg3c4bcc0lnhr1442kk6vwh7c-crate-unarray-0.1.4.tar.gz.drv'
deleting '/nix/store/bjybhpzih7q8311n3fsa6hz8w3fn3041-optparse-applicative-0.19.0.0.tar.gz.drv'
deleting '/nix/store/p4prz2bb96l2dcp51nrmpqaa6lkfw6lc-entropy-Cabal-3.18.patch.drv'
deleting '/nix/store/r0wx984qjpi929f42f2lb45vflfbbnrj-source.drv'
deleting '/nix/store/46g3ikahiawzkxpd7mkkih65xi9arglf-xtrans-1.6.0.tar.xz.drv'
deleting unused links...
note: hard linking is currently saving 8.2 GiB
11493 store paths deleted, 15.9 GiB freed
```
<!-- END mdsh -->

```sh > text $
sudo nix-collect-garbage --delete-old 2>&1 | tail -n 10
```

<!-- BEGIN mdsh -->
```text
deleting '/nix/store/az0rh58xjshpl1zr7jzngphz5gm0ns09-home-manager-path.drv'
deleting '/nix/store/r9ibny3vx06isngrz86srqh7v7vyixhs-nixos-system-poita-27.05.20261224.c6886d4'
deleting '/nix/store/a35c5waqf44jxzz2nlwyfrdd5708m67l-hm-putter.json.drv'
deleting '/nix/store/l67jsqg9hjllrb5vcpfisddasfh952k1-home-manager-files.drv'
deleting '/nix/store/l9j6cwsbkh43ybkq7kxygcmnpndmbcx6-hm_.configzsh.zshrc.drv'
deleting '/nix/store/z4x7hgp96pqbrl6x0vyrb678lvfrp7dy-devenv-2.5.0.drv'
deleting '/nix/store/2crw3f8h7kpg4vp3a65kly58whpb4rx1-nixos-system-poita-27.05.20261224.c6886d4.drv'
deleting unused links...
note: hard linking is currently saving 8.2 GiB
24 store paths deleted, 195.4 MiB freed
```
<!-- END mdsh -->

### `nix fmt`

Calls the flake default formatter.

> [!WARNING]
> This will run commands embedded in markdown.

After a successful and non-idempotent `just switch`, it may make sense to free up disk space by running `nix-collect-garbage`. Formatting the `README.md` file is an unusual way to accomplish this:

```shell
touch README.md
nix fmt
```

### Reclaiming VHD space

The distribution's `ext4.vhdx` is a sparse file, so space freed in Linux goes back to Windows without compacting the disk. After deleting files or collecting garbage:

```sh
sudo fstrim -v /
```

Windows shows the freed space after a few minutes.

> [!WARNING]
> Don't turn sparse mode off (`wsl --manage NixOS --set-sparse false`) to run `optimize-vhd` or `diskpart`: clearing the flag makes the file grow to its full logical size, which can fill `C:`.

## Related projects

- [`ez-configs`]'s author own dotfiles: [ehllie/dotfiles]

## References

- [NVIDIA][nixos/nvidia] ([Official NixOS Wiki][nixos])
- [CUDA][nixos/cuda] ([Official NixOS Wiki][nixos])

## Troubleshooting

- [How would i set a cursor on NixOS using Home Manager?][how-set-cursor-on-nixos-home-manager]

```nix
home.pointerCursor = {
  gtk.enable = true;
  x11.enable = true;
  package = pkgs.vanilla-dmz;
  name = "Vanilla-DMZ";
  size = 28;
};
```

Verify:

```shell
env | grep -i cursor
```

Expected:

```text
XCURSOR_PATH=/home/tarci/.nix-profile/share/icons:/home/tarci/.icons:/home/tarci/.local/share/icons:/home/tarci/.nix-profile/share/icons:/home/tarci/.nix-profile/share/pixmaps:/nix/profile/share/icons:/nix/profile/share/pixmaps:/home/tarci/.local/state/nix/profile/share/icons:/home/tarci/.local/state/nix/profile/share/pixmaps:/etc/profiles/per-user/tarci/share/icons:/etc/profiles/per-user/tarci/share/pixmaps:/nix/var/nix/profiles/default/share/icons:/nix/var/nix/profiles/default/share/pixmaps:/run/current-system/sw/share/icons:/run/current-system/sw/share/pixmaps
XCURSOR_SIZE=28
XCURSOR_THEME=Vanilla-DMZ
```

[cachix]: https://www.cachix.org/
[ehllie/dotfiles]: https://github.com/ehllie/dotfiles
[home manger]: https://github.com/nix-community/home-manager
[how-set-cursor-on-nixos-home-manager]: https://www.reddit.com/r/hyprland/s/y1e6uGyMPG
[nixos]: https://wiki.nixos.org/wiki/NixOS_Wiki
[nixos-wsl]: https://github.com/nix-community/NixOS-WSL
[nixos/cuda]: https://wiki.nixos.org/wiki/CUDA
[nixos/nvidia]: https://wiki.nixos.org/wiki/NVIDIA
[`ez-configs`]: https://github.com/ehllie/ez-configs
[`flake-parts`]: https://flake.parts
