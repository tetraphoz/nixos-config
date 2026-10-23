# P52 thermals and minimal VR

This is a measured starting point and a test plan, **not a validated overclock
or a guarantee of comfortable VR performance**. No live power/fan/voltage/clock
settings were changed during the investigation. No VR workload was launched.

## What the fan investigation found

Read-only observations on 2026-10-22:

- Intel **i7-8850H**, six cores/twelve threads, up to 4.3 GHz stock turbo.
- NVIDIA **Quadro P2000 Mobile**, PCI ID `10de:1cba`, 4 GiB VRAM, proprietary
  driver `580.178.04`. This is not the desktop P2000.
- CPU package/core spikes of **94–97°C** in thinkfan's journal. A sampled
  package reading was 78°C; fans were approximately **4530/4140 RPM**.
- The GPU was idle at **36–37°C, P8, 0% utilization**. That does not measure
  GPU headroom or its behavior during a VR session.
- The live CPU driver was `intel_pstate` in active mode, with both AC governor
  and energy preference set to `performance`; turbo was enabled.
- **Emacs was in a restart loop.** The user service repeatedly loaded 398 Doom
  packages, failed because another Emacs server owned the socket, and restarted
  after only 100 ms. Each attempt consumed about 4.3 CPU seconds in 4.5 wall
  seconds; the restart count exceeded 190 while observing it. An independent
  existing Emacs daemon was left untouched.
- CPU thermal-throttle counters were nonzero (13,596 core / 30,210 package on
  cpu0). These are cumulative since boot, not proof of throttling at every
  instant; compare deltas under a controlled workload.

The fan controller was reacting to genuine CPU heat, not a hot idle GPU.
Its existing curve reaches level 7 above 65°C and full speed above 85°C, with
hysteresis. It considers all CPU cores plus the ThinkPad CPU/GPU sensors.
**Do not silence it by dropping sensors, disabling the daemon, or increasing
critical thresholds.** A dusty heatsink or degraded thermal interface remains
possible, but software readings cannot establish that diagnosis.

### Declarative changes

- `home/tetra.nix`: a bounded, non-spawning `emacsclient` probe skips service
  startup when the default server already responds. It does not take over or
  terminate the existing editor. Failed starts wait 30 seconds, with at most
  three starts in ten minutes before systemd rate-limits the unit. A busy or
  unresponsive server may time out the probe; the restart limit still bounds
  repeated failures. The user must reconcile server ownership before retrying.
- AC policy deliberately remains **`performance` / `performance`**, as
  requested. Battery policy, thermal limits, fan control, and stock turbo also
  remain unchanged. No second power-management daemon is added.

These source changes require activation. They do not cure the currently
running restart loop by themselves. Home Manager intentionally avoids
restarting an active Emacs service during a switch to protect unsaved buffers.
After saving work and confirming which daemon owns the server, reconcile the
service manually; do not kill every Emacs process or delete its socket blindly.
If systemd reports a start-limit failure after fixing ownership, reset its
failure state and start it explicitly. Those are live operations, not validation.

### Repeatable read-only checks

```bash
sensors && tlp-stat -p && systemctl --user show emacs.service -p ActiveState -p MainPID -p NRestarts -p RestartUSec -p StartLimitBurst
```

```bash
journalctl --user -u emacs.service -b --no-pager -n 40 && journalctl -u thinkfan -b --no-pager -n 30
```

```bash
ps -eo pid,comm,pcpu,pmem --sort=-pcpu | head -n 15
```

`ps` CPU percentages are process-lifetime averages. For a current view use
btop or sample `/proc` counters over time. Compare idle readings only after
background builds and service restart loops have stopped. Keep the same AC
adapter, monitor arrangement, and workload when comparing changes.

## CPU undervolting and overclocking

Intel specifies 45 W TDP and a 100°C junction limit for the i7-8850H. The
observed spikes leave little thermal margin for increasing clocks or power.
No OEM-supported multiplier-overclock workflow was established for this P52.
First recover sustained stock performance by eliminating unnecessary work.

Undervolting can sometimes reduce heat at stock performance, **but support
and stable offsets are machine-specific**. This machine reports BIOS 1.36
(`N2CET53W`, May 2020). That does not tell us whether its voltage interface is
locked. Intel's Plundervolt mitigation can lock voltage controls in firmware,
independently of the OS. Do not downgrade BIOS/microcode, disable security
mitigations, or alter hidden firmware variables to bypass that protection.

NixOS provides `services.undervolt`, currently disabled. In this pin it uses
`undervolt` 0.4.0; `coreOffset` applies to **both CPU core and cache**, and
`gpuOffset` means the **Intel iGPU, not the NVIDIA Quadro**. Enabling the
service opens MSR access and applies settings at boot/resume, so it should
not be enabled simply to discover whether the hardware supports tuning.

A future supervised experiment should establish firmware support first, then
make one small temporary change at a time, test both load and idle/resume,
and check for machine-check errors, freezes, and computation failures. There
is no universally safe offset. Save work and have rollback available; even
undervolting can cause silent corruption. Persist settings only after testing.
No offsets, power-limit increases, MSR permissions, or undervolt timer are
added by this change.

## Revisiting `throttled` from the Gentoo setup

[`throttled`](https://github.com/erpalma/throttled) is relevant to this generation
of ThinkPad: it was created to counter firmware/EC resetting CPU package power
and temperature limits. It is **not a fan controller or generic turbo booster**.
The Nixpkgs pin provides **0.11** and `services.throttled.enable`; upstream's
current documentation describes newer releases, so use the pinned source when
checking behavior. No dependency update or throttled service was enabled.

A read-only AC snapshot showed:

| Interface | Long-term PL1 | Short-term PL2 | PL1 window |
| --- | --- | --- | --- |
| MSR RAPL | 55 W | 78 W | about 28 s |
| MMIO RAPL | 45 W | 78 W | about 28 s |

Both package interfaces were enabled. The distinct MMIO limit can constrain
power even if the MSR limit is higher, but **45 W matches this CPU's nominal
TDP** and does not by itself establish an erroneous firmware clamp. Four
samples over nine seconds kept the same PL1 values, and the thermal-throttle
counters did not advance within that short window. This was not a controlled
sustained load test. We have not demonstrated the low-power reset problem that
would justify a daemon constantly rewriting these registers.

Important details before enabling it:

- The shipped **0.11 defaults set AC PL1 and PL2 to 44 W and the trip target
  to 95°C**. Those are not P52-specific performance settings; blindly enabling
  them would lower some currently reported limits.
- **`throttled.py --monitor` is not read-only.** In 0.11 it performs MSR
  capability probes and starts the same power-setting thread as the daemon,
  in addition to displaying measurements. Even a disabled configuration is
  checked after some register-access setup. Do not run it as a harmless probe.
- `services.throttled.enable` installs a root service and enables MSR writes.
  `extraConfig` replaces the entire upstream INI file, rather than merging it.
- Keep experimental `HWP_Mode` **omitted**, not merely set to `False`, when
  TLP owns EPP. In 0.11 even `False` calls the HWP setter with its default
  preference; `True` continually writes load-dependent preferences. Neither
  should compete with the requested TLP AC `performance` policy or GameMode.
- Keep `Disable_BDPROCHOT` false. External PROCHOT may reflect a VRM, charger,
  battery, or other component's real thermal/power limit; bypassing it can
  defeat protection even when CPU temperature alone looks acceptable.
- Do not run throttled's voltage control and `services.undervolt` together.
  It cannot bypass firmware voltage locks. Do not raise IccMax, cTDP, or the
  thermal target speculatively, or remove kernel security protections to make
  register writes work.

`turbostat` is now included from the host's kernel package set for a supervised
baseline. The following is a **privileged measurement command**, not an
activation or a load generator; it was not run during this investigation:

```bash
sudo turbostat --quiet --Summary --interval 1 --num_iterations 30 --show Busy%,Bzy_MHz,PkgWatt,PkgTmp,CoreTmp
```

Record this alongside btop, fan speeds, RAPL sysfs limits, and throttle-counter
deltas during the **same real workload** before/after a proposed change. Check
both MSR and MMIO package limits, including after unplug/replug and resume.
Do not infer power consumption from TDP or a configured limit. If low clocks
coincide with high temperatures, fix cooling/workload first. If temperatures
are moderate but a low PL1 unexpectedly appears and repeatedly resets, a
P52-specific throttled configuration becomes a justified next experiment.
If limits stay stable, a resident limit-rewriting daemon may add no benefit.
No such experiment, voltage write, stress load, or power-limit increase has
been performed here.

Pinned references: [NixOS module](https://github.com/NixOS/nixpkgs/blob/da6dc0e7b26060f2f71ce3ef7088fb56ee44fa36/nixos/modules/services/hardware/throttled.nix),
[0.11 configuration](https://github.com/erpalma/throttled/blob/v0.11/etc/throttled.conf),
[0.11 control and monitor code](https://github.com/erpalma/throttled/blob/v0.11/throttled.py),
[TLP conflicts](https://linrunner.de/tlp/faq/conflicts.html).

## What the Quadro permits—and what it does not establish

Read-only NVML queries returned:

| Item | Observation |
| --- | --- |
| Graphics clock | Default application clock 1556 MHz; reported maximum 1607 MHz. |
| Memory clock | Reported maximum 3004 MHz. |
| Graphics/memory VF offset ranges | Both `[0, 0]` on this driver/device. |
| Power-management mode | Not supported. |
| Power telemetry | Draw unavailable; a nonsensical 5001 W limit is reported. |
| Thermal slowdown counter | Zero in the sampled report. |
| Software power-cap counter | Nonzero cumulative time; not a current-load measurement. |

**Do not use the bogus power limit as a tuning target.** No setter was tested.
The reported clock limits do not prove sustained clocks or overclock headroom.
Current offset queries expose no usable nonzero adjustment range.

NVML controls can work independently of Wayland when supported, but device and
firmware restrictions still apply. `Coolbits` instead exposes unsupported
NV-CONTROL **X11** features; it is not a general Wayland overclocking switch,
and NVIDIA's documentation does not promise clock offsets for this mobile
Quadro. Its voltage feature is not a general undervolting interface. Generic
`nvidia-smi --lock-gpu-clocks` recipes target Volta and newer, not this Pascal
GPU. Do not apply desktop-P2000 or modern GeForce tuning recipes to it.

Lenovo marks the P52's P3200 configuration as VR-ready, not its P2000.
Treat reduced-resolution desktop VR as an experiment; do not expect native
Quest 3 resolution in demanding games from a small overclock.

## A conservative Quest 3 / WayVR trial

1. Resolve the Emacs restart loop and establish an idle thermal baseline first.
2. Use **WiVRn + WayVR alone**. Do not run SteamVR, a demanding VR game, and a
   Sunshine host simultaneously for the baseline.
3. Capture one desktop. If a separate output is needed, start with one
   `1920x1080@60` runtime output, not multiple 1440p/4K screens. Existing
   Hyprland capture-crash caveats still apply; save work before testing.
4. In the WiVRn headset client, select **72 Hz if offered**, about **60% render
   resolution**, and initially **50% foveated encoding**. The render-resolution
   slider scales each dimension; 60% means about 36% as many render pixels,
   not a guaranteed 64% frame-time reduction. Adjust upward for readable text.
5. Use hardware **NVENC**, initially HEVC/H.265, 8-bit. The mobile P2000 can
   encode H.264 and HEVC, not AV1. NVENC avoids CPU video encoding but does not
   remove rendering, copying, compositing, or network costs.
6. Prefer a wired laptop-to-access-point connection and a clean nearby headset
   Wi-Fi link. Measure encode, network, decode, and render timing separately.
7. Leave Application SpaceWarp off for the baseline, then assess half-rate
   operation and its artifacts separately if full rate cannot be sustained.

At 72 Hz there are **13.9 ms per frame**, versus 11.1 ms at 90 Hz. A 60 Hz
captured desktop does not mean the headset compositor itself runs at 60 Hz.
Encoding foveation reduces stream detail/bandwidth; it does **not** guarantee
that applications render fewer peripheral pixels. Quest 3 has no eye tracking.

### Use the actual WiVRn 26.9 schema

The flake overrides WiVRn to **26.9**. Older examples using server JSON keys
`encoders`, `rendering_device`, or `scale` do not configure those functions in
this version. Render resolution, refresh rate, and encoding foveation are
headset-client controls.

Historical connection logs from October 17 show NVENC/H.265 **10-bit** and
several dropped IDR frames. This confirms hardware encoding was used in those
sessions, but does not identify the cause of frame drops: network, rendering,
and other pipeline stages still need separate measurement.

`hosts/p52/vr.nix` now specifies this conservative baseline in
`services.wivrn.config.json`, retaining the existing WayVR application wrapper:

```nix
encoder = {
  encoder = "nvenc";
  codec = "h265";
};
"bit-depth" = 8;
```

This schema was checked against the pinned source and evaluated successfully;
it has **not** been applied or benchmarked. Eight-bit surfaces can reduce
intermediate storage/bandwidth relative to ten-bit, at the cost of color
precision and possible banding; a frame-time benefit is not established.
Compare H.264 if HEVC causes issues. Do not fall back to CPU `x264` as a
performance optimization on this machine.
NixOS passes a generated configuration file with `-f`; editing a mutable
`~/.config/wivrn/config.json` is not a reliable override here.

WayVR is launched through `nvidia-offload` and GameMode, but that wrapper does
not select the WiVRn server's Vulkan device. WiVRn itself prefers a discrete
GPU. Verify the selected GPU in connection logs; if it selects incorrectly,
`services.wivrn.monadoEnvironment.XRT_COMPOSITOR_FORCE_GPU_INDEX` can select a
**verified Vulkan enumeration index**. Do not assume it is zero or use a PCI
ID as the index.

For a read-only GPU sample while testing:

```bash
nvidia-smi --query-gpu=timestamp,name,pstate,temperature.gpu,utilization.gpu,utilization.encoder,memory.used,clocks.gr,clocks.mem --format=csv -l 1
```

Inspect `nvidia-smi -q -d PERFORMANCE,CLOCK,TEMPERATURE` alongside frame-time
statistics. Historical power-cap/throttle counters must be compared as deltas.
The upstream NVENC notes describe a possible CUDA-induced **P2** state limit;
investigate only if actual streaming remains in P2 and a controlled comparison
shows an impact. No speculative `CudaNoStablePerfLimit` profile is installed.

## Sources

- [Intel i7-8850H specifications](https://www.intel.com/content/www/us/en/products/sku/134899/intel-core-i78850h-processor-9m-cache-up-to-4-30-ghz/specifications.html)
- [Intel undervolting vulnerability FAQ](https://www.intel.com/content/www/us/en/support/articles/000055804/processors.html)
- [Lenovo P52 specifications](https://psref.lenovo.com/syspool/Sys/PDF/ThinkPad/ThinkPad_P52/ThinkPad_P52_Spec.pdf)
- [Lenovo BIOS history](https://download.lenovo.com/pccbbs/mobiles/n2cuj30w.txt)
- [TLP processor settings](https://linrunner.de/tlp/settings/processor.html)
- [NixOS undervolt module at the current pin](https://github.com/NixOS/nixpkgs/blob/da6dc0e7b26060f2f71ce3ef7088fb56ee44fa36/nixos/modules/services/hardware/undervolt.nix)
- [undervolt 0.4.0](https://github.com/georgewhewell/undervolt/tree/0.4.0)
- [NVIDIA 580 Coolbits documentation](https://download.nvidia.com/XFree86/Linux-x86_64/580.178.04/README/xconfigoptions.html)
- [NVIDIA-SMI documentation](https://docs.nvidia.com/deploy/nvidia-smi/index.html)
- [NVIDIA NVML device commands](https://docs.nvidia.com/deploy/nvml-api/api/group__nvmlDeviceCommands.html)
- [NVIDIA codec support matrix](https://developer.nvidia.com/video-encode-decode-support-matrix)
- [WiVRn 26.9 configuration](https://github.com/WiVRn/WiVRn/blob/v26.9/docs/configuration.md)
- [WiVRn 26.9 client controls](https://github.com/WiVRn/WiVRn/blob/v26.9/client/scenes/gui_settings.cpp)
- [WiVRn 26.9 GPU selection](https://github.com/WiVRn/WiVRn/blob/v26.9/server/utils/wivrn_vk_bundle.cpp)
- [WiVRn 26.9 NVENC P-state notes](https://github.com/WiVRn/WiVRn/blob/v26.9/docs/nvenc.md)
