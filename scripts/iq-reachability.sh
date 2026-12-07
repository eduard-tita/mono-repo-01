#!/usr/bin/env bash
# Runs the Sonatype IQ CLI with reachability analysis against an IQ Server.
#
# Usage: scripts/iq-reachability.sh [java|js|dotnet|all]   (default: all)
# Env:   IQ_CLI_JAR   path to nexus-iq-cli jar (required)
#        IQ_SERVER    IQ Server URL            (default http://localhost:8070)
#        IQ_USER / IQ_PASSWORD  credentials or user token (required)
#        IQ_APP       application public ID    (default: mono-repo-01 for "all", mono-repo-01-<eco> otherwise)
#        IQ_STAGE     policy stage             (default build)
#        DOTNET_CONFIGURATION  Debug (default) or Release
# The CLI exits with 1 on policy violations; this is expected for this intentionally vulnerable project.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
: "${IQ_CLI_JAR:?set IQ_CLI_JAR to the nexus-iq-cli jar}"
: "${IQ_USER:?set IQ_USER}"
: "${IQ_PASSWORD:?set IQ_PASSWORD}"
IQ_SERVER="${IQ_SERVER:-http://localhost:8070}"
IQ_STAGE="${IQ_STAGE:-build}"
DOTNET_CONFIGURATION="${DOTNET_CONFIGURATION:-Debug}"
target="${1:-all}"
IQ_APP="mono-repo-01"

JAVA_ZIP="$(ls "$ROOT"/java-project/target/java-project-*-dist.zip 2>/dev/null | head -1)"
DOTNET_DIR="$ROOT/dotnet-project/UmbracoTestApp/bin/$DOTNET_CONFIGURATION/net8.0"

java_args=(-ra -rn org.sonatype.examples.monorepo)
js_args=(-rajs -rjs index.js -rjr js-project)
dotnet_args=(-radn -resdn DOTNET_MAIN -rndn UmbracoTestApp)

args=(); targets=()
case "$target" in
  java)   args+=("${java_args[@]}");   targets+=("$JAVA_ZIP") ;;
  js)     args+=("${js_args[@]}");     targets+=(js-project/package-lock.json) ;;
  dotnet) args+=("${dotnet_args[@]}"); targets+=("$DOTNET_DIR") ;;
  all)    args+=("${java_args[@]}" "${js_args[@]}" "${dotnet_args[@]}")
          targets+=("$JAVA_ZIP" js-project/package-lock.json "$DOTNET_DIR") ;;
  *) echo "unknown target: $target (expected java|js|dotnet|all)" >&2; exit 2 ;;
esac

mkdir -p "$ROOT/target"
cd "$ROOT"
java -jar "$IQ_CLI_JAR" \
  -s "$IQ_SERVER" -a "$IQ_USER:$IQ_PASSWORD" -i "$IQ_APP" -t "$IQ_STAGE" \
  -rr "target/reachability-result-$target.json" \
  "${args[@]}" "${targets[@]}"
rc=$?
echo "IQ CLI exit code: $rc (1 = policy violations, expected)"
exit $rc
