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
deleting '/nix/store/c8w7vppsgci9279kvfq3x3qy0lkc6nv7-ripgrep-16.0.0'
deleting '/nix/store/f1071lvm2q1rsx36za9xip6qdfk2rn32-source'
deleting '/nix/store/mgkfjghq55id77wf2krvsabqd3hsic03-boot.json'
deleting '/nix/store/qw9m5jj170v09y0vaq5lg584x9rmwaag-requests-toolbelt-1.0.0.tar.gz.drv'
deleting '/nix/store/03zcxgv0wvfhll75sn6f6xg0lrk8vbnh-support-later-python.patch.drv'
deleting '/nix/store/5n9j6dq0wbcgvg27jwdc03i07rmsvbak-hg-archive.drv'
deleting '/nix/store/l8v1jilvybrizr53bzhys7n7z5zhw81r-expandvars-1.1.2.tar.gz.drv'
deleting unused links...
note: hard linking is currently saving 8.6 GiB
1505 store paths deleted, 5.4 GiB freed
```
<!-- END mdsh -->

```sh > text $
sudo nix-collect-garbage --delete-old 2>&1 | tail -n 10
```

<!-- BEGIN mdsh -->
```text
deleting '/nix/store/bc8vbndni07nvky8941f1cmlqmfszi83-system-units'
deleting '/nix/store/bw6qs39wj4rsl5izfw6jm1f11598xysh-unit-nix-daemon.service'
deleting '/nix/store/cl2c3v11mhgy7rsh8fmlfsrqvrfrh5y1-X-Restart-Triggers-nix-daemon'
deleting '/nix/store/anza1la53k87bid70x99z30vclm1xzj7-unit-nix-daemon.service.drv'
deleting '/nix/store/6smgjq9j5jpshpka7zdwbpiz82d2wbah-X-Restart-Triggers-nix-daemon.drv'
deleting '/nix/store/8pgvv5fcxcmyb307llmvcd4ja4lb91kp-nix.conf'
deleting '/nix/store/1x1w08hy5x4wl11lvgq88p69dwc5hnlq-nix.conf.drv'
deleting unused links...
note: hard linking is currently saving 8.6 GiB
13 store paths deleted, 93.1 KiB freed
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
