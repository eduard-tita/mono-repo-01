# reachability-monorepo

Mono-repo for testing **reachability analysis on Java, JavaScript and .NET in a single run**.
Each project is intentionally vulnerable and calls some of its vulnerable methods (reachable)
while leaving others uncalled (not reachable).

| Folder | Build manifest | Reachable vulnerabilities | Expected NOT reachable |
| --- | --- | --- | --- |
| `java-project` | `pom.xml` | guava 30.1-jre `Files.createTempDir()` (CVE-2023-2976); snakeyaml 1.30 `Yaml.load()` (CVE-2022-1471) | log4j-core 2.16.0, bcprov-jdk15on 1.69 (on classpath, never called) |
| `js-project` | `package.json`, `package-lock.json` | axios 1.6.0: `mergeConfig()`, `AxiosHeaders/constructor()`, `normalizeValue()`, `toFormData/build()`, `formDataToJSON()` | `httpAdapter()`, `setProxy()`, `dispatchBeforeRedirect()`, `FormDataPart/constructor()` (dynamic dispatch / unexported) |
| `dotnet-project` | `UmbracoTestApp/UmbracoTestApp.csproj` | Umbraco 10.8.0 `AuthenticationController.PostLogin` (CVE-2025-46736) and `GetPasswordConfig` (CVE-2025-49147); transitive: `SharpZipLib` 1.2.0 `TarArchive.ExtractContents` via Cake.Compression (CVE-2021-32840), `SharpCompress` 0.30.1 `WriteAllToDirectory` via Clowd.Squirrel (CVE-2026-44788) | |

Details on why individual axios methods are or are not reachable are in the original standalone
project notes (`~/tests/js-calflow-01/README.md`).

## Prerequisites

* Java 17+ and Apache Maven 3.9+
* Node.js 18+ and `npm` on the `PATH` (override with `-Dnpm.executable=...`)
* .NET 8 SDK on the `PATH` (override with `-Ddotnet.executable=...`)
* Network access to Maven Central, the npm registry and nuget.org
* For analysis: the BOM Xray CLI (`~/projects/bomxray`, `./build rebuild`) and/or the IQ CLI (`~/projects/iq-cli`), and `jq` for the helper script summaries

## Build everything

Maven from the root builds all three projects:

```bash
mvn clean package
```

| Module | What Maven does | Output (scan target) |
| --- | --- | --- |
| `java-project` | compile, jar, assemble dist zip | `java-project/target/java-project-1-SNAPSHOT-dist.zip` |
| `js-project` | `npm ci`, then `npm start` as a smoke test (local HTTP server only) | `js-project/package-lock.json`, `js-project/node_modules/` |
| `dotnet-project` | `dotnet restore`, `dotnet build` | `dotnet-project/UmbracoTestApp/bin/Debug/net8.0/` |

Build one project: `mvn clean package -pl java-project` (or `js-project`, `dotnet-project`).
Release .NET build: `-Ddotnet.configuration=Release` (output in `bin/Release/net8.0`; set `DOTNET_CONFIGURATION=Release` for the scripts).
The `NU1902` / `CA1416` .NET warnings are expected.

## Reachability analysis with the BOM Xray CLI (no server needed)

`scripts/bomxray-reachability.sh [java|js|dotnet|all]` runs the analysis and writes call-path evidence to
`target/evidence/{java,js,dotnet}.json`, then lists the sinks that are reachable. A sink missing from
`evidence` is not reachable.

```bash
export BOMXRAY_JAR=~/projects/bomxray/cli/target/bomxray-cli-1.3.1-SNAPSHOT-executable.jar  # default

scripts/bomxray-reachability.sh java     # Java only
scripts/bomxray-reachability.sh js       # JavaScript only
scripts/bomxray-reachability.sh dotnet   # .NET only
scripts/bomxray-reachability.sh          # all three (same as "all")
```

Expected result: 2 reachable Java sinks, 4 reachable JS sinks (`mergeConfig()`, `normalizeValue()`,
`toFormData/build()`, `formDataToJSON()`), 4 reachable .NET sinks.
Unlike the IQ CLI, BOM Xray does not talk to HDS, so the vulnerable-method signatures are listed in the script.

## Reachability analysis with the Sonatype IQ CLI (IQ Server)

Needs a running IQ Server and an application per run. Each violation is reported as `Reachable`,
`Not-reachable` or `Unknown`. The CLI exits with `1` on policy violations; that is expected here.

```bash
export IQ_CLI_JAR=~/projects/iq-cli/target/nexus-iq-cli-2.17.1-SNAPSHOT.jar
export IQ_SERVER=http://localhost:8070
export IQ_USER=admin IQ_PASSWORD=admin123      # or a user token

scripts/iq-reachability.sh java     # app ID mono-repo-01-java
scripts/iq-reachability.sh js       # app ID mono-repo-01-js
scripts/iq-reachability.sh dotnet   # app ID mono-repo-01-dotnet
scripts/iq-reachability.sh all      # app ID mono-repo-01, all three ecosystems in one scan
```

Override the application with `IQ_APP`, the stage with `IQ_STAGE` (default `build`). Reachability
results are written to `target/reachability-result-<target>.json`.

### The underlying commands (run from the repo root)

Java:

```bash
java -jar "$IQ_CLI_JAR" -s "$IQ_SERVER" -a "$IQ_USER:$IQ_PASSWORD" -i mono-repo-01-java -t build \
  -ra -rn org.sonatype.examples.monorepo \
  java-project/target/java-project-1-SNAPSHOT-dist.zip
```

JavaScript:

```bash
java -jar "$IQ_CLI_JAR" -s "$IQ_SERVER" -a "$IQ_USER:$IQ_PASSWORD" -i mono-repo-01-js -t build \
  -rajs -rjs index.js -rjr js-project \
  js-project/package-lock.json
```

.NET:

```bash
java -jar "$IQ_CLI_JAR" -s "$IQ_SERVER" -a "$IQ_USER:$IQ_PASSWORD" -i mono-repo-01-dotnet -t build \
  -radn -resdn DOTNET_MAIN -rndn UmbracoTestApp \
  dotnet-project/UmbracoTestApp/bin/Debug/net8.0
```

All at once (single run, single application, one command):

```bash
java -jar "$IQ_CLI_JAR" -s "$IQ_SERVER" -a "$IQ_USER:$IQ_PASSWORD" -i mono-repo-01 -t build \
  -ra -rn org.sonatype.examples.monorepo \
  -rajs -rjs index.js -rjr js-project \
  -radn -resdn DOTNET_MAIN -rndn UmbracoTestApp \
  java-project/target/java-project-1-SNAPSHOT-dist.zip \
  js-project/package-lock.json \
  dotnet-project/UmbracoTestApp/bin/Debug/net8.0
```

| Flag | Meaning |
| --- | --- |
| `-ra`, `-rn` | Enable Java reachability; application namespace(s) |
| `-rajs`, `-rjs`, `-rjr` | Enable JavaScript reachability; source files to analyze; JS project root (dir with `package.json`) |
| `-radn`, `-resdn`, `-rndn` | Enable .NET reachability; entrypoint strategy; application namespace(s) |
| `-rr <file>` | Write machine-readable reachability results |
| `-rnp`, `-rdnp` | Paths to `node` / `dotnet` if not on the `PATH` |

Note: `-rjs` source files and `-rjr` are resolved against the current directory, so run from the repo root.
If the combined run does not behave as expected in your IQ CLI version, run the three ecosystems separately as above.

## Layout

```
pom.xml                 root aggregator (modules: java-project, js-project, dotnet-project)
scripts/                bomxray-reachability.sh, iq-reachability.sh
java-project/           Maven jar + dist zip (App.java)
js-project/             npm project (index.js, package.json, package-lock.json), wrapped by a Maven pom
dotnet-project/         .NET 8 console app (UmbracoTestApp/), wrapped by a Maven pom
```
