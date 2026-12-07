#!/usr/bin/env bash
# Runs the BOM Xray CLI reachability analysis (no IQ Server needed) and writes call-path evidence
# to target/evidence/{java,js,dotnet}.json.
#
# Usage: scripts/bomxray-reachability.sh [java|js|dotnet|all]   (default: all)
# Env:   BOMXRAY_JAR  path to the bomxray-cli executable jar
#        DOTNET_CONFIGURATION  Debug (default) or Release
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BOMXRAY_JAR="${BOMXRAY_JAR:-$HOME/projects/bomxray/cli/target/bomxray-cli-1.3.1-SNAPSHOT-executable.jar}"
DOTNET_CONFIGURATION="${DOTNET_CONFIGURATION:-Debug}"
OUT="$ROOT/target/evidence"
mkdir -p "$OUT"

bomxray() { java -jar "$BOMXRAY_JAR" --quiet "$@"; }

run_java() {
  local zip
  zip="$(ls "$ROOT"/java-project/target/java-project-*-dist.zip | head -1)"
  bomxray scan java \
    resolve-files "$zip" \
    workspace2-resolve \
    callflow-entrypoint-strategy JAVA_MAIN --namespace org.sonatype.examples.monorepo \
    callflow-analyze \
    callflow-method-sinks \
      'com/google/common/io/Files.createTempDir()Ljava/io/File;' \
      'org/yaml/snakeyaml/Yaml.load(Ljava/lang/String;)Ljava/lang/Object;' \
    callflow-compressed-evidence \
    json-export --pretty "$OUT/java.json"
}

run_js() {
  (cd "$ROOT/js-project" && bomxray scan javascript \
    agent-launch \
    include-project . --source-files index.js \
    workspace-resolve \
    callflow-analyze \
    callflow-signature-targets \
      'AxiosHeaders/constructor()' 'mergeConfig()' 'normalizeValue()' \
      'toFormData/build()' 'formDataToJSON()' 'formDataToJSON/buildPath()' \
      'httpAdapter()' 'httpAdapter/dispatchHttpRequest()' 'setProxy()' \
      'dispatchBeforeRedirect()' 'FormDataPart/constructor()' \
    callflow-compressed-evidence --max-paths 20 \
    json-export "$OUT/js.json" \
    agent-shutdown)
}

run_dotnet() {
  bomxray scan dotnet \
    resolve-project "$ROOT/dotnet-project/UmbracoTestApp/bin/$DOTNET_CONFIGURATION/net8.0" \
    workspace-resolve \
    callflow-entrypoint-strategy DOTNET_MAIN --namespace UmbracoTestApp \
    callflow-analyze --algorithm RTA_PLUS \
    callflow-method-sinks \
      'System.Threading.Tasks.Task`1<Microsoft.AspNetCore.Mvc.ActionResult`1<Umbraco.Cms.Core.Models.ContentEditing.UserDetail>> Umbraco.Cms.Web.BackOffice.Controllers.AuthenticationController::PostLogin(Umbraco.Cms.Web.Common.Models.LoginModel)' \
      'System.Collections.Generic.IDictionary`2<System.String,System.Object> Umbraco.Cms.Web.BackOffice.Controllers.AuthenticationController::GetPasswordConfig(System.Int32)' \
      'System.Void ICSharpCode.SharpZipLib.Tar.TarArchive::ExtractContents(System.String)' \
      'System.Void SharpCompress.Readers.IReaderExtensions::WriteAllToDirectory(SharpCompress.Readers.IReader,System.String,SharpCompress.Common.ExtractionOptions)' \
    callflow-compressed-evidence \
    json-export --pretty "$OUT/dotnet.json"
}

summary() {
  local f="$OUT/$1.json"
  echo "== $1: reachable sinks ($f)"
  jq -r '.evidence | keys[] | "  " + .' "$f"
}

targets=("${@:-all}")
[[ "${targets[0]}" == "all" ]] && targets=(java js dotnet)
for t in "${targets[@]}"; do
  case "$t" in
    java|js|dotnet) echo ">> $t"; "run_$t"; summary "$t" ;;
    *) echo "unknown target: $t (expected java|js|dotnet|all)" >&2; exit 2 ;;
  esac
done
