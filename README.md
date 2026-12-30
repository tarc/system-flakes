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
deleting '/nix/store/c2q3c32db38c3fpyynv4y9mnybaj5nj0-unicode-script-0.5.8'
deleting '/nix/store/nzcbvajq9xk6i01v61nd3cmsbdmsxmkj-claude.zst'
deleting '/nix/store/d3p6hkbfvd9ylk3gd7lhp0pvdngz6vh4-wayland-cursor-0.31.14'
deleting '/nix/store/papxwgajjqb60yf5k036j0bgjxp1zdsf-shuttle-0.8.1'
deleting '/nix/store/h54373dikgh05admfydigahd1kn5dhpr-scoped-tls-1.0.1'
deleting '/nix/store/rhgz9j8szbpknzzjd87nsjxbfrahq5zx-object-0.37.3'
deleting '/nix/store/iz6v5n550n08fg2xsncdzcizkcjwfh3f-wyz-0.5.1'
deleting unused links...
note: hard linking is currently saving 9.9 GiB
3894 store paths deleted, 10.5 GiB freed
```
<!-- END mdsh -->

```sh > text $
sudo nix-collect-garbage --delete-old 2>&1 | tail -n 10
```

<!-- BEGIN mdsh -->
```text
deleting '/nix/store/n2v6p36r2qgir622r5vy6p9yk6g81qsm-lazy-options.json.drv'
deleting '/nix/store/apxni5cffmynpyxlqx9rcnfdhvrf7mfm-source'
deleting '/nix/store/y0siybr44n5139b8qjlh0bygz33xlmsw-git-credential-manager-3.1.0.drv'
deleting '/nix/store/7mif9hgdllxrigj31n33611p52vzl536-source'
deleting '/nix/store/zs9jssdnkmaac08n6mw5gn51ayf5175h-issue'
deleting '/nix/store/q6jmszlqsvhpxnshp0qhhh6iyl43zx49-issue.drv'
deleting '/nix/store/5cd618f46wg97397krw6bws4yv1cvgba-source'
deleting unused links...
note: hard linking is currently saving 9.3 GiB
105 store paths deleted, 272.1 MiB freed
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
