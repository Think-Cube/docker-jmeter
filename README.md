# docker-jmeter

[Apache JMeter](https://jmeter.apache.org/) on Java 21 for load tests from the command line and distributed tests across containers, in one image for both the controller and the servers.

Images are built for `linux/amd64` and `linux/arm64`, run as a non-root user and ship with an SBOM, build provenance and a keyless signature.

## Images

Images are published to GitHub Container Registry as `ghcr.io/think-cube/jmeter`.

| Tag | Meaning | Changes? |
|---|---|---|
| `1.0.0` | Exact release | Never |
| `1.0`, `1`, `latest` | Newest matching release | With each release |
| `edge` | Newest build of `main` | With each merge and weekly rebuild |
| `edge-YYYYMMDD` | Weekly rebuild of `main` with current OS patches | Never |
| `sha-<commit>` | Build of one `main` commit | Never |

For production, pin by digest: `ghcr.io/think-cube/jmeter:1.0.0@sha256:...`.

## Usage

Run a test plan from the current directory and write an HTML report next to it:

```bash
docker run --rm -v "$PWD:/work" ghcr.io/think-cube/jmeter:1 \
  jmeter -n -t plan.jmx -l results.jtl -e -o report
```

The image runs as `app` (UID/GID `10001`) in `/work`. JMeter writes results, logs and reports there, so make the mounted directory writable by UID `10001` or run with your own IDs: `--user "$(id -u):$(id -g)"`.

Pass properties to the plan with `-J`, and JVM options with `JVM_ARGS`:

```bash
docker run --rm -v "$PWD:/work" -e JVM_ARGS="-Dhttps.proxyHost=proxy.example.com" \
  ghcr.io/think-cube/jmeter:1 jmeter -n -t plan.jmx -Jusers=50 -Jduration=300 -l results.jtl
```

### Distributed tests

Start servers with `jmeter-server` and drive them from a controller with `-R`. Each process must announce an address the others can reach, with `-Djava.rmi.server.hostname`:

```bash
docker network create jmeter

for i in 1 2; do
  docker run -d --name jmeter-server-$i --network jmeter ghcr.io/think-cube/jmeter:1 \
    jmeter-server -Djava.rmi.server.hostname=jmeter-server-$i
done

docker run --rm --name jmeter-controller --network jmeter -v "$PWD:/work" ghcr.io/think-cube/jmeter:1 \
  jmeter -n -t plan.jmx -R jmeter-server-1,jmeter-server-2 \
    -Djava.rmi.server.hostname=jmeter-controller -X -l results.jtl -e -o report
```

Every server runs the whole plan, so two servers with 50 users each generate 100 users. `-X` stops the servers when the test ends.

The image sets fixed ports in `bin/user.properties`, so that firewalls and network policies can allow them:

| Port | Used by |
|---|---|
| `1099` | `jmeter-server` registry |
| `50000` | `jmeter-server` objects |
| `60001`, `60002` | results and thread events sent back to the controller, on the two ports after `client.rmi.localport` |

RMI over SSL is turned off, because it needs the same keystore on every process. Keep these ports on a private network, or turn SSL back on with `-Jserver.rmi.ssl.disable=false` and a mounted `rmi_keystore.jks`.

### Memory

The heap is 75% of the container's memory limit instead of JMeter's fixed 1 GB, so set a memory limit, such as `--memory 2g`. Override it with the `HEAP` environment variable, for example `-e HEAP="-Xms2g -Xmx2g"`.

### Plugins

The image contains JMeter without plugins. Add the ones a plan needs in your own image:

```dockerfile
FROM ghcr.io/think-cube/jmeter:1
COPY --chown=10001:10001 plugins/*.jar /opt/jmeter/lib/ext/
```

## What is in the image

- Apache JMeter, in the version named on the `ARG JMETER_VERSION` line of the `Dockerfile`, verified against its SHA-512 checksum
- Eclipse Temurin Java 21 runtime on Alpine Linux, in the version named on the `FROM` line
- JMeter's documentation, examples and Windows scripts are left out
- FreeMarker, which renders the HTML report, is replaced with a release that fixes a critical vulnerability in the one JMeter ships

Two optional parts of JMeter are left out, because they bundle libraries with critical vulnerabilities that have no fix JMeter can load:

| Left out | Used for |
|---|---|
| Apache Tika | `Document (text)` in assertions and extractors, which reads text from PDF and Office responses |
| Neo4j Java driver and the Bolt sampler | Load tests against Neo4j over Bolt |

A plan that needs them can add them back in its own image, accepting those vulnerabilities.

## Verify an image

Check the signature:

```bash
cosign verify ghcr.io/think-cube/jmeter:1.0.0 \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '^https://github\.com/Think-Cube/workflows/\.github/workflows/container-image\.yml@refs/tags/v.+$'
```

Read the SBOM and provenance:

```bash
docker buildx imagetools inspect ghcr.io/think-cube/jmeter:1.0.0 --format '{{ json .SBOM }}'
docker buildx imagetools inspect ghcr.io/think-cube/jmeter:1.0.0 --format '{{ json .Provenance }}'
```

## Build and test locally

```bash
docker build -t jmeter:local .
bash tests/smoke.sh jmeter:local
```

The smoke test runs a small plan without the GUI, then again distributed between a controller and a server container, and checks that every sample succeeded.

## Support

Only the newest release receives fixes. `main` is rebuilt every week, and images with fixable critical vulnerabilities are not published. Report security issues through [GitHub private vulnerability reporting](https://github.com/Think-Cube/docker-jmeter/security/advisories/new).

## License

This project is licensed under the [MIT License](LICENSE). Apache JMeter is licensed under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).

## Contribution

Feel free to contribute by opening issues or pull requests. Your feedback and improvements are highly appreciated!
