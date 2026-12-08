# Homomorphic Encryption in Smart Mobility

A C++ simulation that compares a **privacy-preserving smart mobility platform**,
which computes on encrypted data using homomorphic encryption (Microsoft SEAL),
with an identical **non-privacy-preserving** version that uses plaintext, and
measures what the privacy costs.

This is the implementation for my Bachelor thesis *"Privacy Preserving Smart
Mobility Environments: How Feasible Is Homomorphic Encryption in a Smart
Mobility Environment?"* (University of Leipzig, Chair of Data Privacy and
Security, 2023).

## Why

Smart mobility platforms (one app to search, book and pay for trains, e-bikes,
taxis and so on) process sensitive data: where users go, when, how often and
for how much. Even anonymized, such data can reveal home and work locations,
health issues or political activity. Conventional encryption doesn't help
much, because the platform has to decrypt the data to compute prices.
**Homomorphic encryption (HE)** allows computing directly on ciphertexts, so
the platform can calculate a booking total without ever seeing the numbers.

The open question is **performance**: HE is known to be expensive. This
project measures exactly how expensive, in a realistic multi-party setting.

## What it simulates

Five parties, each a standalone application, communicating via **gRPC**:

| Party | Role |
|---|---|
| **Client** | The user: searches, books, pays, rides |
| **Platform** | Cloud platform connecting all parties |
| **Mobility Provider** | Offers rides (tram, e-bike, ...) |
| **Invoice Clerk** | Payment / billing provider |
| **Transporter** | The vehicle or mobility device |

Every party exists **twice**:

- `secret/`: encrypts and computes on ciphertexts with Microsoft SEAL
- `public/`: does the same work in plaintext, as a baseline

Only values that need computation are encrypted (unit prices, coefficients,
discounts, seat prices, timestamps). Strings such as names are not, since
encrypting them was outside the scope of this study.

### Requests

- **Search / SearchSecretly**: the client sends its public key; the mobility
  provider returns rides encrypted under it.
- **BookAsymmetricOnPlatform**: the platform computes the journey total on
  ciphertexts (`unitPrice × coefficient`, relinearize, `− discount`,
  `+ seatPrice`, summed over all rides). Only the client can decrypt it.
- **BookOnMobilityProviders**: two mobility providers each compute their
  ride's total on ciphertexts; the platform sums them.
- **Usage (Start/End)**: start and end timestamps are encrypted; the client
  computes `(end − start) × unitPrice` on ciphertexts.
- **Payment**: the client contacts the invoice clerk directly. The platform
  deliberately does not forward this request, so no single party learns both
  user details and travel details.

## Architecture

```
src/
├── benchmark/   Benchmark app (Google Benchmark) that sends the measured requests
├── proto/       Protocol Buffers: Secret-, Public- and SharedCommunication.proto
├── public/      Plaintext apps: client, invoice_clerk, mobility_provider,
│                platform, transporter (+ public_shared)
├── secret/      HE apps: same five parties + secret_shared (SEAL wrapper, tests)
└── shared/      Common utilities and base classes (Utils, Timer, ...) + tests
cmake/           Build configuration, incl. ApplicationConfig.cmake
scripts/         PowerShell scripts to set up vcpkg, run the apps, benchmark and profile
report/          Benchmark results (JSON), written by the benchmark scripts
VTune/           Intel VTune profiling data from the thesis measurements <!-- TODO: confirm -->
```

The SEAL wrapper in `secret/secret_shared` is layered:

- **SealKeys**: all encryption parameters (scheme, poly modulus degree, plain
  modulus, encoding/batching, CKKS scale)
- **SealInfo**: builds `seal::EncryptionParameters` and `seal::SEALContext`
- **SealOperations**: encode, encrypt, decrypt, add, subtract, serialize.
  Contexts are cached per parameter set, because creating one is expensive.
- **CustomSealOperations**: adds key handling (public/secret keys, encryptor,
  decryptor) for parties that encrypt or decrypt with their own keys

## Tech stack

C++23 · Microsoft SEAL 4.1 · gRPC + Protocol Buffers · Boost.Program_options ·
log4cplus · doctest · Google Benchmark · CMake · vcpkg · Intel VTune Profiler

## Building

The project was developed with **CLion on Windows**, which is also the setup
the run scripts expect. Dependencies are declared in `vcpkg.json` and
installed automatically on the first configure. That run takes a while,
because gRPC, SEAL and Boost are built from source.

Prerequisites:

- Visual Studio 2022 (MSVC with C++23 support)
- CMake 3.23 or newer
- Git
- CLion (recommended) or Ninja

1. **Install vcpkg (one-time).** This installs vcpkg to `C:\vcpkg` and sets
   the `VCPKG_ROOT` environment variable:

   ```powershell
   .\scripts\vcpkg.ps1
   ```

   Restart CLion or your terminal afterwards so it picks up `VCPKG_ROOT`. If
   vcpkg already lives elsewhere, set `VCPKG_ROOT` to that path, or pass
   `-DCMAKE_TOOLCHAIN_FILE=<vcpkg>/scripts/buildsystems/vcpkg.cmake` to CMake.

2. **Build.** Choose one of the following.

   **In CLion:** open the folder, add a CMake profile with build type
   **RelWithDebInfo** (under *Settings → Build, Execution, Deployment →
   CMake*), and build all targets. CLion places the build in
   `cmake-build-relwithdebinfo`, which is where the scripts look.

   **From the command line,** in a *Developer PowerShell for VS*:

   ```powershell
   cmake -S . -B cmake-build-relwithdebinfo -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo
   cmake --build cmake-build-relwithdebinfo
   ```

## Running

All scripts are run from the **repo root**. They start the servers in order
(invoice clerk → mobility provider → transporter → platform), wait between
each, then start the client or benchmark.

| Script | What it does |
|---|---|
| `scripts\SecretTestRunner.ps1` | Runs the HE version of all parties, then `secretClient.exe` |
| `scripts\PublicTestRunner.ps1` | Runs the plaintext version, then `publicClient.exe` |
| `scripts\Benchmark.ps1` | Starts the servers, runs `benchmark.exe`, writes JSON results to `report\` |
| `scripts\VTune.ps1` | Same as `Benchmark.ps1`, but every process runs under Intel VTune hotspot analysis (500 requests, as in the thesis). Needs admin rights and VTune in its default install path. |

Edit the variables at the top of each script to choose the scheme, batching,
number of requests, and whether to benchmark the secret apps, the public apps
or only context creation.

### Options

**Scheme values:** `1` = BFV, `2` = CKKS, `3` = BGV

All secret applications accept:

| Option | Short | Meaning |
|---|---|---|
| `--schemeType` | `--st` | HE scheme (see values above) |
| `--plainModulus` | `--pm` | Plain modulus (BFV/BGV) |
| `--polyModulusDegree` | `--pmd` | Polynomial modulus degree (power of 2) |
| `--encodingEnabled` | `--ee` | Enable batching/encoding |
| `--scalePower` | `--sp` | CKKS scale as a power of 2 |
| `--numberOfRequests` | `--nor` | Number of requests to send |
| `--portUrl` | `--pu` | Server address |

The benchmark app additionally takes:

| Option | Meaning |
|---|---|
| `--tu` | Time unit: `0` ns, `1` µs, `2` ms, `3` s |
| `--is` | `true` = benchmark the secret (HE) apps, `false` = the public ones |
| `--ic` | `true` = benchmark SEALContext creation only |

It also accepts the standard Google Benchmark flags, such as
`--benchmark_out=<file>`.

Results are written to `report\bench_<scheme>_<batching>_<n>`,
`report\bench_public_<n>` or `report\bench_context_<n>`.

Example of starting one app by hand (CKKS, which requires encoding):

```powershell
.\secretClient.exe --st 2 --ee true
```

> **All secret applications must run with the same encryption parameters**,
> otherwise ciphertexts can't be exchanged. Defaults (ports, encryption
> parameters, whether tests are built) are set in `cmake/ApplicationConfig.cmake`.
> `--scalePower` is ignored by BFV/BGV.

## Results

Measured over 500 iterations per request with Intel VTune (CPU time only, no
network latency), using poly modulus degree 16384 and plain modulus 1024, on
an i7-1165G7 with 32 GB RAM and Windows 11.

| | Plaintext | HE (best → worst scheme) |
|---|---|---|
| Booking request | ~0.2 ms | ~235 ms (CKKS) → ~500 ms (BFV) |
| Usage request | ~0.4 ms | ~79 ms (CKKS) → ~172 ms (BFV) |
| SEALContext creation (one-time) | — | ~364 ms (CKKS) → ~1.2 s (BFV/BGV) |
| Public + relinearization keys | — | ~5.6 MB (CKKS) → ~18.5 MB (BFV/BGV) |
| Memory per application | 59–112 MB | ~100–330 MB |

**Findings**

- HE is roughly three orders of magnitude slower than plaintext, but stays in
  the millisecond range, which is practical for interactive use.
- **CKKS** was fastest and lightest, but its results are approximate (accurate
  to more than two decimals) and scales must be managed.
- **BFV** had the slowest evaluation (~66 ms vs. ~3 ms); **BGV** had the
  slowest encryption.
- **Batching** brought no benefit for single small values (2–18), but it is
  needed for larger values without inflating the plain modulus.

## Limitations and security notes

- **Educational research prototype**, not production code.
- **Platform:** the run scripts are PowerShell and Windows-specific. The CMake
  build itself is not tied to Windows, but other platforms are untested.
- **Malleability:** HE is IND-CPA secure but malleable by design, so it is not
  secure against chosen-ciphertext attacks. A real system needs MACs or
  signatures for integrity and origin validation.
- **Unverified computation:** clients cannot verify that the cloud computed
  correctly.
- **Partial encryption:** only numeric values that need computation are
  encrypted; strings are sent in plaintext.
- **CPU time only:** network latency was not measured.

## License

[MIT](LICENSE) © 2023 Yasin Akbas
