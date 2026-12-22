# melange-sandbox

An unprivileged sandbox image for building Wolfi/Alpine packages with
[melange](https://github.com/chainguard-dev/melange) inside a Kubernetes
sandbox that cannot create namespaces — specifically a
[kagent](https://kagent.dev) Agent Substrate Actor.

## Why

`melange build` runs each pipeline step under `bwrap`, which needs user and
mount namespaces. Substrate Actors get neither:

- `ate-api` validates `capabilities.add` against a fixed list that excludes
  `CAP_SYS_ADMIN`, and rejects `ALL`
  (`substrate internal/resources/validate.go`);
- probes inside a live Actor: `bwrap` fails with `Failed to make / slave` /
  `Creating new namespace failed`, `unshare -m` is denied, `chroot` is denied
  (`CAP_SYS_CHROOT` is not granted either), and microVM guests get no
  `/dev/kvm`, which rules out `--runner qemu` for the native architecture;
- `ptrace(PTRACE_TRACEME)` **is** permitted, which is what
  [proot](https://proot-me.github.io/) needs.

## How

`bin/bwrap` is a PATH shim: melange resolves `bwrap` with `exec.LookPath`
(`pkg/container/bubblewrap_runner.go`), so the shim translates the flags melange
actually passes into a `proot -r <guest> -b ...` invocation that presents the
same filesystem view without namespaces. Unknown flags are dropped rather than
fatal — the enclosing sandbox already provides isolation, so what matters here is
the guest's view of `/`, `/proc`, `/dev` and the working directory.

Base is Alpine (musl) on purpose: `proot` is packaged there, the signing keys ship
with the base image, and it keeps builds off `apk.cgr.dev` (authenticated) and
`packages.wolfi.dev` (403 from some networks).

## Usage

```sh
melange build hello.yaml --runner bubblewrap --arch x86_64
```

Known limits: proot is ptrace-based, so expect a slowdown; steps that mount
tmpfs or need real device nodes will need the recipe adjusted.

## Images

`ghcr.io/nexaflow-public/melange-sandbox` (public, pullable without credentials —
Substrate pulls workload images anonymously).
