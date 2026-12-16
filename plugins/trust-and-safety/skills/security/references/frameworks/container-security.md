---
title: Container Hardening and Runtime Security
description: Original MIT-licensed defensive checklist for container image provenance, non-root execution, kernel isolation, secret hygiene, resource controls, and supply-chain verification.
---

# Container Hardening and Runtime Security

This reference provides repository-original, MIT-licensed engineering controls for authoring, building, scanning, and running OCI containers safely across local development, CI/CD, and production orchestrators.

## 1. Image Provenance and Minimal Base Images

* **Digest pinning:** Pin every `FROM` base image by immutable SHA-256 digest (`image@sha256:...`) rather than mutable tags (`latest`, major/minor tags).
* **Minimal runtime images:** Prefer distroless, scratch, or minimal hardened base images in final stages; omit compilers, shells, package managers, and debugging utilities not needed at runtime.
* **Multi-stage builds:** Isolate build toolchains, source code, and test dependencies in builder stages and copy only compiled artifacts and runtime libraries into the final image.
* **Trusted registries:** Restrict base image pulls to approved internal mirrors or verified publisher namespaces and enforce registry allowlists in admission controllers.

## 2. Non-Root Execution and Immutable Filesystems

* **Explicit non-root user:** Define a dedicated non-root numeric UID/GID (`USER 10001:10001`) in the Containerfile/Dockerfile and enforce `runAsNonRoot: true` in orchestrator manifests.
* **Read-only root filesystem:** Configure `readOnlyRootFilesystem: true` and mount bounded, `noexec,nosuid,nodev` ephemeral tmpfs volumes only for directories that legitimately require writes (such as `/tmp` or cache paths).
* **Least-privilege file ownership:** Keep application binaries and configuration owned by root (mode `0555`/`0444`) and writable only where explicitly required so a compromised runtime process cannot tamper with its own code.
* **Prevent privilege escalation:** Set `allowPrivilegeEscalation: false` (and `no-new-privileges:true` in Compose/Docker) to prevent `setuid`/`setgid` binaries or file capabilities from elevating process privileges.

## 3. Linux Capabilities, Kernel Profiles, and Namespace Isolation

* **Drop all capabilities first:** Start with `CAP_DROP: [ALL]` and add back only the narrowest capability strictly required (prefer binding unprivileged ports >= 1024 over granting `CAP_NET_BIND_SERVICE`).
* **Never run privileged containers:** Reject `privileged: true`, host PID/IPC/network namespace sharing (`hostPID`, `hostIPC`, `hostNetwork`), and raw host device or container-daemon socket mounts (`/var/run/docker.sock`, `/run/containerd/containerd.sock`).
* **Syscall and MAC confinement:** Apply a non-default or `RuntimeDefault` seccomp profile alongside AppArmor or SELinux labels to restrict dangerous syscalls and kernel attack surface.
* **Strong workload sandboxing:** For untrusted or multi-tenant workloads, isolate containers behind micro-VM or user-space kernel runtimes (such as Kata Containers or gVisor) and enable Linux user namespaces.

## 4. Secret Handling and Build-Time Hygiene

* **Zero baked-in secrets:** Never place API keys, tokens, certificates, SSH keys, or credentials in `ENV`, `ARG`, `COPY`, or image layers; layer history remains inspectable even after files are deleted in later layers.
* **BuildKit secret mounts:** Use `--mount=type=secret` during builds when private package registries or internal feeds require authentication so credentials never persist in image layers or build caches.
* **Clean build context:** Maintain a strict `.dockerignore` excluding `.git/`, `.env*`, credentials, local tracking folders, and build artifacts from the build context.
* **Runtime secret injection:** Mount secrets at runtime via dedicated secrets stores or short-lived workload identities (OIDC/managed identity/CSI secrets driver) with memory-backed volumes and automated rotation.

## 5. Resource Limits, Cgroups, and Network Segmentation

* **CPU, memory, and PID quotas:** Set explicit memory limits, CPU requests/limits, ephemeral storage caps, and `pidsLimit` on every container to prevent noisy-neighbor exhaustion or process-table saturation.
* **Default-deny network policies:** Enforce namespace and pod-level egress and ingress network policies allowing only required service-to-service ports and DNS/registry endpoints; block access to cloud instance metadata endpoints unless explicitly required and identity-scoped.
* **Transport security:** Terminate and enforce TLS for ingress and inter-service traffic (mTLS where supported) rather than relying on flat overlay networks.

## 6. Supply-Chain Verification, SBOM, and Runtime Integrity

* **Automated vulnerability and misconfiguration scanning:** Scan Containerfiles, orchestrator manifests, and built images in CI for known CVEs, root execution, dangerous capabilities, and exposed secrets; gate releases on severity thresholds with tracked VEX exceptions when needed.
* **SBOM generation and image signing:** Generate an SPDX or CycloneDX SBOM per built digest, attach SLSA build provenance attestations, and sign images with keyless or KMS-backed signing (for example, Sigstore Cosign).
* **Admission-time signature verification:** Verify image signatures, digests, and policy compliance at deployment admission so unsigned or unapproved artifacts cannot run.
* **Runtime telemetry and immutability:** Stream structured container audit logs and runtime anomaly events (unexpected process execution, privilege changes, unauthorized egress) to centralized monitoring, and rebuild rather than patching running containers in place.

## Review Checklist Summary

| Control Area              | Verification Evidence                                                                                |
|---------------------------|------------------------------------------------------------------------------------------------------|
| Image provenance          | Base image pinned by `@sha256:` digest; multi-stage build; minimal runtime base                      |
| Non-root & read-only      | Numeric non-root `USER`; `readOnlyRootFilesystem: true`; `allowPrivilegeEscalation: false`           |
| Kernel isolation          | `CAP_DROP: ALL`; no `privileged`, host namespaces, or daemon socket mounts; seccomp/AppArmor active  |
| Secret hygiene            | No secrets in `ENV`/`ARG`/layers; `.dockerignore` excludes sensitive files; runtime secret injection |
| Resource & network bounds | CPU/memory/PID limits configured; default-deny egress/ingress policies                               |
| Supply chain              | CI image scan, SBOM + provenance attestation, signed digest verified at admission                    |

---

Original repository content licensed under MIT.
