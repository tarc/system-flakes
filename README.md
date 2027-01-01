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
deleting '/nix/store/yx2k9246l92fk1k820d50j24k6qk69w9-core-graphics-0.24.0'
deleting '/nix/store/dl0999vzig90cv7n5v9xjcsyzxickj6j-notify-8.2.0'
deleting '/nix/store/asy1jny682piazj3q0v98psq3kl2kjil-crate-poly1305-0.9.1.tar.gz'
deleting '/nix/store/c2q3c32db38c3fpyynv4y9mnybaj5nj0-unicode-script-0.5.8'
deleting '/nix/store/d3p6hkbfvd9ylk3gd7lhp0pvdngz6vh4-wayland-cursor-0.31.14'
deleting '/nix/store/papxwgajjqb60yf5k036j0bgjxp1zdsf-shuttle-0.8.1'
deleting '/nix/store/rhgz9j8szbpknzzjd87nsjxbfrahq5zx-object-0.37.3'
deleting unused links...
note: hard linking is currently saving 8.6 GiB
2267 store paths deleted, 4.4 GiB freed
```
<!-- END mdsh -->

```sh > text $
sudo nix-collect-garbage --delete-old 2>&1 | tail -n 10
```

<!-- BEGIN mdsh -->
```text
deleting '/nix/store/6hgda8izqrbiwc9n4fm6z1qrc7byz77n-home-configuration-reference-manpage.drv'
deleting '/nix/store/impx9392rjik33ky822l8fvzsdd2yq7x-options.json.drv'
deleting '/nix/store/4jkpfwl00qcs03xi141i24r61kksbxxz-system-units'
deleting '/nix/store/y5rsv7y5ll4qab3ad36cbkmja60z4sy0-unit-home-manager-tarci.service'
deleting '/nix/store/6arryy43wridbzpiw54mf7v68d5p4px0-home-manager-generation'
deleting '/nix/store/arrn16v200d4h693xyvjkyqzly349svq-home-manager-path'
deleting '/nix/store/fpbfdzpqvjyb3dm1l818mr4109ns0pm6-home-configuration-reference-manpage'
deleting unused links...
note: hard linking is currently saving 8.6 GiB
17 store paths deleted, 6.1 MiB freed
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
