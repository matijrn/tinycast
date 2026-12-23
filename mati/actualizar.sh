#!/bin/bash
# Tinycast Mati: compila en GitHub la última Tinycast Beta con tus cambios, la firma y la instala.
#
# Uso: mati/actualizar.sh [opción]
#   (sin opción)     si hay una Beta nueva, o tu rama cambió, compila, prueba e instala
#   --comprobar      solo dice en qué estado está todo; no cambia nada
#   --forzar         lo intenta de nuevo aunque ya esté al día o antes haya fallado
#   --sin-claude     ante un conflicto, avisa sin pedir a Claude que lo resuelva
#   --sin-instalar   compila, prueba y firma, pero no toca /Applications ni la rama mati
#   --compilar-aqui  compila y prueba en GitHub el commit de la carpeta actual (lo usa Claude)
#   --ayuda          muestra esto
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

APP_NAME="Tinycast Beta"
BUNDLE_ID="com.abueammar.tinycast.beta"
DEST="/Applications/$APP_NAME.app"
BRANCH="mati"
CANDIDATE="mati-candidata"
WORK="$HOME/Library/Caches/Tinycast-Mati"
TREE="$WORK/candidata"
DOWNLOAD="$WORK/descarga"
BUILT="$DOWNLOAD/$APP_NAME.app"
LOGS="$HOME/Library/Logs/Tinycast-Mati"
INSTALLED_REV="$WORK/commit-instalado"
FAILURE="$WORK/fallo"
DETAIL_FILE="$WORK/detalle.txt"
RUN_ID=""

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$(git -C "$SCRIPT_DIR" rev-parse --path-format=absolute --git-common-dir)")"
FORK="$(git -C "$REPO" remote get-url origin 2>/dev/null | sed -E 's#^.*github\.com[:/]##; s#\.git$##' || true)"

log() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }

notify() {
    osascript -e 'on run argv' -e 'display notification (item 2 of argv) with title (item 1 of argv)' \
        -e 'end run' "$1" "$2" >/dev/null 2>&1 || true
}

usage() { sed -n '2,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

latest_beta() {
    git -C "$REPO" tag -l 'v*-beta.*' | awk -F'-beta.' '{ print $2 " " $0 }' | sort -n | tail -1 |
        cut -d' ' -f2
}

base_of() { git -C "$1" describe --tags --abbrev=0 --match 'v*-beta.*' "$2"; }

# El último commit que cambia la app: tocar solo mati/ no obliga a compilar ni a instalar otra vez.
app_rev() { git -C "$1" log -1 --format=%H "$2" -- . ':(exclude)mati'; }

beta_number() { echo "${1##*-beta.}"; }

plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null || true; }

team_of() { codesign -dv "$1" 2>&1 | sed -n 's/^TeamIdentifier=//p'; }

# Tu certificado se busca en el llavero, para no publicar tu nombre en el fork: "<huella> <equipo>".
signing_identity() {
    security find-identity -v -p codesigning |
        sed -n -E 's/^ *[0-9]+\) ([0-9A-F]{40}) "Developer ID Application: .*\(([A-Z0-9]+)\)"$/\1 \2/p' |
        head -1
}

claude_ready() {
    local status
    status="$(claude auth status 2>/dev/null || true)"
    [[ "$status" == *'"loggedIn": true'* ]]
}

# Avisa una sola vez por motivo; si no, la tarea repetiría la misma notificación cada hora.
give_up() {
    local reason="$1" title="$2" message="$3" record="$LATEST $REV $1"
    log "ERROR: $message"
    if [ "$(cat "$FAILURE" 2>/dev/null)" != "$record" ] || [ "$MODE" = --forzar ]; then
        notify "Tinycast Mati: $title" "$message Sigues con la versión instalada."
    fi
    echo "$record" >"$FAILURE"
    exit 1
}

api() { gh api "repos/$FORK/$1" "${@:2}"; }

run_for() {
    api "actions/runs?head_sha=$1&event=push&per_page=20" \
        --jq '[.workflow_runs[] | select(.path | startswith(".github/workflows/mati.yml"))][0].id // empty'
}

artifact_is_alive() {
    [ "$(api "actions/runs/$1/artifacts" \
        --jq '[.artifacts[] | select(.name == "tinycast-mati" and (.expired | not))] | length')" != 0 ]
}

# Compila y prueba en GitHub el commit de una carpeta. 0: bien (RUN_ID); 1: falla el código;
# 3: falla GitHub o la red, y conviene reintentar más tarde.
build_in_cloud() {
    local dir="$1" tag="$2" sha ref state="" waited=0 broken
    : >"$DETAIL_FILE"
    if [ -n "$(git -C "$dir" status --porcelain)" ]; then
        echo "Hay cambios sin commit en $dir." | tee "$DETAIL_FILE"
        return 1
    fi
    sha="$(app_rev "$dir" HEAD)" || return 1
    ref="compilar/${tag#v}"
    RUN_ID="$(run_for "$sha")" || return 3
    if [ -n "$RUN_ID" ]; then
        state="$(api "actions/runs/$RUN_ID" --jq '"\(.status) \(.conclusion // "")"')" || return 3
        case "$state" in
        "completed success") artifact_is_alive "$RUN_ID" || { gh run rerun -R "$FORK" "$RUN_ID" || return 3; } ;;
        "completed failure") [ "$MODE" != --forzar ] || gh run rerun -R "$FORK" "$RUN_ID" --failed || return 3 ;;
        completed*) gh run rerun -R "$FORK" "$RUN_ID" || return 3 ;;
        esac
    else
        log "Subiendo ${tag#v} con tus cambios a $FORK para compilarla…"
        git -C "$dir" push -q -f origin "$sha:refs/heads/$ref" || return 3
        while [ -z "$RUN_ID" ]; do
            [ $waited -lt 180 ] || { log "GitHub no empezó a compilar."; return 3; }
            sleep 10
            waited=$((waited + 10))
            RUN_ID="$(run_for "$sha" || true)"
        done
    fi
    log "Compilando y probando en https://github.com/$FORK/actions/runs/$RUN_ID"
    waited=0
    while state="$(api "actions/runs/$RUN_ID" --jq '"\(.status) \(.conclusion // "")"' 2>/dev/null || true)" &&
        [[ "$state" != completed* ]]; do
        [ $waited -lt 5400 ] || { log "GitHub tarda demasiado."; return 3; }
        sleep 20
        waited=$((waited + 20))
    done
    git -C "$dir" push -q origin ":refs/heads/$ref" 2>/dev/null || true
    [ "$state" != "completed success" ] || { log "Compilación y pruebas correctas."; return 0; }

    broken="$(api "actions/runs/$RUN_ID/jobs" \
        --jq '.jobs[].steps[] | select(.conclusion == "failure") | .name' 2>/dev/null || true)"
    gh run view -R "$FORK" "$RUN_ID" --log-failed >"$LOGS/compilacion.log" 2>&1 || true
    if ! grep -Eq '^(Compilar|Pruebas de tus cambios)$' <<<"$broken"; then
        log "GitHub no pudo completar la compilación (${state#completed }: ${broken:-sin detalle})."
        return 3
    fi
    {
        echo "Pasos que fallaron en GitHub: $(tr '\n' ',' <<<"$broken")"
        grep -E 'error:|✘|TEST FAILED|BUILD FAILED' "$LOGS/compilacion.log" | cut -f3- | sort -u | head -40
    } | tee "$DETAIL_FILE"
    log "Registro completo: $LOGS/compilacion.log"
    return 1
}

# GitHub la entrega sin tu firma; se firma aquí, de dentro hacia fuera, con sus mismos permisos.
download_and_sign() {
    local tag="$1" identity hash team item main="$BUILT/Contents/MacOS/$APP_NAME" flags
    identity="$(signing_identity)"
    [ -n "$identity" ] || { log "No encuentro tu certificado Developer ID Application en el llavero."; return 1; }
    hash="${identity% *}"
    team="${identity#* }"
    rm -rf "$DOWNLOAD"
    mkdir -p "$DOWNLOAD"
    gh run download -R "$FORK" "$RUN_ID" -n tinycast-mati -D "$DOWNLOAD" || return 1
    ditto -x -k "$DOWNLOAD/Tinycast-Mati.zip" "$DOWNLOAD" || return 1
    [ "$(plist "$BUILT" CFBundleIdentifier)" = "$BUNDLE_ID" ] &&
        [ "$(plist "$BUILT" CFBundleShortVersionString)" = "${tag#v}" ] ||
        { log "La descarga no es la $APP_NAME ${tag#v}."; return 1; }

    flags=(--force --options runtime --timestamp --preserve-metadata=identifier,entitlements --sign "$hash")
    while IFS= read -r item; do
        [ "$item" != "$main" ] || continue
        file -b "$item" | grep -q '^Mach-O' || continue
        codesign "${flags[@]}" "$item" 2>>"$LOGS/firma.log" || { log "No pude firmar ${item#"$BUILT"/}."; return 1; }
    done < <(find "$BUILT/Contents" -type f | awk '{ print gsub("/", "/") " " $0 }' | sort -rn | cut -d' ' -f2-)
    codesign "${flags[@]}" "$BUILT" 2>>"$LOGS/firma.log" || { log "No pude firmar la app."; return 1; }

    codesign --verify --deep --strict "$BUILT" || { log "La firma no es válida."; return 1; }
    [ "$(team_of "$BUILT")" = "$team" ] || { log "La firma no es la tuya."; return 1; }
    [[ "$(codesign -d --entitlements - --xml "$BUILT" 2>/dev/null)" != *get-task-allow* ]] ||
        { log "La app lleva permisos de depuración."; return 1; }
    log "Descargada y firmada con tu Developer ID."
}

prepare_tree() {
    git -C "$REPO" worktree prune
    if [ -e "$TREE/.git" ]; then
        git -C "$TREE" rebase --abort >/dev/null 2>&1 || true
        git -C "$TREE" checkout -q -f -B "$CANDIDATE" "$BRANCH"
        git -C "$TREE" clean -q -fd
    else
        rm -rf "$TREE"
        git -C "$REPO" worktree add -q -f -B "$CANDIDATE" "$TREE" "$BRANCH"
    fi
}

ask_claude() {
    local problem="$1" request="$WORK/peticion-claude.md"
    {
        cat "$TREE/mati/instrucciones-claude.md"
        printf '\n## Esta vez\n\n- Beta nueva: `%s`\n- Base anterior: `%s`\n' "$LATEST" "$BASE"
        printf -- '- Problema: **%s**\n\n```\n%s\n```\n' "$problem" "$(cat "$DETAIL_FILE")"
    } >"$request"
    log "Pidiendo a Claude que adapte tus cambios ($problem)…"
    (
        cd "$TREE"
        # Cada compilación en GitHub tarda: sus comandos pueden durar hasta dos horas.
        GIT_EDITOR=true GIT_SEQUENCE_EDITOR=true \
            BASH_DEFAULT_TIMEOUT_MS=7200000 BASH_MAX_TIMEOUT_MS=7200000 \
            claude -p "$(cat "$request")" --model opus \
            --permission-mode acceptEdits \
            --allowedTools Read Edit Write Glob Grep \
            "Bash(git status:*)" "Bash(git diff:*)" "Bash(git log:*)" "Bash(git show:*)" \
            "Bash(git rebase:*)" "Bash(git add:*)" "Bash(git commit:*)" "Bash(git rm:*)" \
            "Bash(git restore:*)" "Bash(git checkout:*)" "Bash(git grep:*)" \
            "Bash(git ls-files:*)" "Bash(git merge-base:*)" "Bash(git rev-parse:*)" \
            "Bash(./mati/actualizar.sh --compilar-aqui)" "Bash(ls:*)" "Bash(cat:*)" \
            "Bash(head:*)" "Bash(tail:*)" "Bash(grep:*)" \
            --disallowedTools "Bash(git push:*)" "Bash(git remote:*)" "Bash(git tag:*)" \
            "Bash(git branch:*)" WebFetch WebSearch
    ) </dev/null >"$LOGS/claude.log" 2>&1 || log "Claude terminó con error."
    tail -15 "$LOGS/claude.log"
}

# Solo vale si quedó sobre la Beta nueva, terminada y con todo en commits.
candidate_is_sound() {
    git -C "$TREE" merge-base --is-ancestor "$LATEST" "$CANDIDATE" || return 1
    [ "$(git -C "$TREE" symbolic-ref --short -q HEAD)" = "$CANDIDATE" ] || return 1
    [ ! -d "$(git -C "$TREE" rev-parse --path-format=absolute --git-path rebase-merge)" ] || return 1
    [ ! -d "$(git -C "$TREE" rev-parse --path-format=absolute --git-path rebase-apply)" ] || return 1
    [ -z "$(git -C "$TREE" status --porcelain)" ]
}

install_app() {
    local was_running=0 tries=0 incoming="/Applications/.Tinycast-Mati-nueva.app" previous="$WORK/anterior.app"
    rm -rf "$incoming"
    ditto "$BUILT" "$incoming" || return 1
    if pgrep -xq "$APP_NAME"; then
        was_running=1
        osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
        while pgrep -xq "$APP_NAME" && [ $tries -lt 20 ]; do sleep 0.5; tries=$((tries + 1)); done
        pkill -x "$APP_NAME" 2>/dev/null || true
        sleep 1
    fi
    if [ -d "$DEST" ]; then
        rm -rf "$previous"
        if ! mv "$DEST" "$previous"; then
            log "macOS no deja reemplazar $DEST."
            rm -rf "$incoming"
            [ $was_running = 0 ] || open "$DEST"
            return 1
        fi
    fi
    if ! mv "$incoming" "$DEST"; then
        [ ! -d "$previous" ] || mv "$previous" "$DEST"
        [ $was_running = 0 ] || open "$DEST"
        return 1
    fi
    log "Instalada en $DEST (la anterior queda en $previous)."
    [ $was_running = 0 ] || open "$DEST"
}

# La punta anterior de tu rama queda en refs/mati/anterior.
promote_candidate() {
    [ "$(git -C "$REPO" rev-parse "$BRANCH")" != "$(git -C "$REPO" rev-parse "$CANDIDATE")" ] || return 0
    git -C "$REPO" update-ref refs/mati/anterior "$BRANCH"
    if [ "$(git -C "$REPO" symbolic-ref --short -q HEAD)" = "$BRANCH" ]; then
        git -C "$REPO" reset -q --keep "$CANDIDATE"
    else
        git -C "$REPO" branch -q -f "$BRANCH" "$CANDIDATE"
    fi
}

MODE="${1:-}"
case "$MODE" in
"" | --comprobar | --forzar | --sin-claude | --sin-instalar | --compilar-aqui) ;;
--ayuda | -h | --help) usage; exit 0 ;;
*) usage; exit 64 ;;
esac

mkdir -p "$WORK" "$LOGS"
[ -n "$FORK" ] || { echo "Falta el remoto origin con tu fork de Tinycast."; exit 1; }

if [ "$MODE" = --compilar-aqui ]; then
    here="$(git rev-parse --show-toplevel)"
    build_in_cloud "$here" "$(base_of "$here" HEAD)"
    exit $?
fi

if [ "$MODE" != --comprobar ]; then
    # En una terminal se ve el progreso; la tarea programada solo escribe el registro.
    if [ -t 1 ]; then
        exec > >(tee -a "$LOGS/actualizar.log") 2>&1
    else
        exec >>"$LOGS/actualizar.log" 2>&1
    fi
    LOCK="$WORK/bloqueo"
    if ! mkdir "$LOCK" 2>/dev/null; then
        owner="$(cat "$LOCK/pid" 2>/dev/null || true)"
        if [ -n "$owner" ] && kill -0 "$owner" 2>/dev/null; then
            log "Ya hay una actualización en marcha."
            exit 0
        fi
        rm -rf "$LOCK" && mkdir "$LOCK"
    fi
    echo $$ >"$LOCK/pid"
    trap 'rm -rf "$LOCK"' EXIT
fi

if ! git -C "$REPO" fetch -q --tags upstream 2>/dev/null; then
    log "Sin conexión con GitHub; se reintentará en la próxima comprobación."
    exit 0
fi
LATEST="$(latest_beta || true)"
BASE="$(base_of "$REPO" "$BRANCH" || true)"
[ -n "$LATEST" ] && [ -n "$BASE" ] || { log "No encontré las etiquetas de la Beta."; exit 1; }
REV="$(git -C "$REPO" rev-parse "$BRANCH")"
IDENTITY="$(signing_identity)"
NEWER=0
[ "$(beta_number "$LATEST")" -gt "$(beta_number "$BASE")" ] && NEWER=1
OURS=0
[ -d "$DEST" ] && [ "$(team_of "$DEST")" = "${IDENTITY#* }" ] &&
    [ "$(cat "$INSTALLED_REV" 2>/dev/null)" = "$(app_rev "$REPO" "$BRANCH")" ] && OURS=1
FAILED_BEFORE="$(cat "$FAILURE" 2>/dev/null || true)"
case "$FAILED_BEFORE" in
"$LATEST $REV "*) FAILED_BEFORE="${FAILED_BEFORE##* }" ;;
*) FAILED_BEFORE="" ;;
esac

if [ "$MODE" = --comprobar ]; then
    echo "Beta publicada más reciente:  $LATEST"
    echo "Tu rama $BRANCH está sobre:     $BASE ($(git -C "$REPO" rev-list --count "$BASE..$BRANCH") commits tuyos)"
    echo "Instalada en /Applications:   $(plist "$DEST" CFBundleShortVersionString) ($([ $OURS = 1 ] && echo "tu versión" || echo "no es tu versión actual"))"
    echo "Claude para los choques:      $(claude_ready && echo "con sesión iniciada" || echo "sin sesión: ejecuta claude y escribe /login")"
    [ -z "$FAILED_BEFORE" ] || echo "Último intento fallido:       $FAILED_BEFORE (repítelo con --forzar)"
    if [ $NEWER = 1 ]; then
        echo "→ Hay una Beta nueva: se compilará $LATEST con tus cambios."
    elif [ $OURS = 0 ]; then
        echo "→ Falta instalar tu compilación actual."
    else
        echo "→ Todo al día."
    fi
    exit 0
fi

if [ "$MODE" != --forzar ]; then
    if [ $NEWER = 0 ] && [ $OURS = 1 ]; then
        log "Al día: ${BASE#v} con tus cambios."
        exit 0
    fi
    if [ "$FAILED_BEFORE" = codigo ] || { [ "$FAILED_BEFORE" = sin-sesion ] && ! claude_ready; }; then
        log "${LATEST#v} sigue pendiente ($FAILED_BEFORE); no se repite hasta que cambie algo."
        exit 0
    fi
fi

log "Beta publicada: $LATEST · tu rama: $BASE · instalada: $(plist "$DEST" CFBundleShortVersionString)"
prepare_tree
TARGET="$BASE"
PROBLEM=""
: >"$DETAIL_FILE"
if [ $NEWER = 1 ]; then
    TARGET="$LATEST"
    log "Moviendo tus cambios de $BASE a $LATEST…"
    # Con la fecha del autor, repetir el intento da el mismo commit y no se compila dos veces.
    if ! git -C "$TREE" rebase -q --committer-date-is-author-date --onto "$LATEST" "$BASE" "$CANDIDATE" \
        >"$DETAIL_FILE" 2>&1; then
        {
            echo "Archivos en conflicto:"
            git -C "$TREE" status --porcelain | grep -E '^(DD|AU|UD|UA|DU|AA|UU)' || true
        } >>"$DETAIL_FILE"
        git -C "$TREE" rebase --abort >/dev/null 2>&1 || true
        PROBLEM="conflicto"
        cat "$DETAIL_FILE"
    fi
fi

if [ -z "$PROBLEM" ]; then
    result=0
    build_in_cloud "$TREE" "$TARGET" || result=$?
    case $result in
    0) ;;
    3) log "Se reintentará en la próxima comprobación."; exit 0 ;;
    *) PROBLEM="compilación o pruebas" ;;
    esac
fi

if [ -n "$PROBLEM" ]; then
    [ $NEWER = 1 ] || give_up codigo "no compila" "Tu rama $BRANCH falla sobre ${BASE#v} ($PROBLEM)."
    [ "$MODE" != --sin-claude ] || give_up codigo "hay que adaptar tus cambios" "La Beta ${LATEST#v} choca con ellos ($PROBLEM)."
    claude_ready || give_up sin-sesion "Claude necesita sesión" \
        "La Beta ${LATEST#v} choca con tus cambios. Ejecuta claude en Terminal y escribe /login."
    notify "Tinycast Mati" "La Beta ${LATEST#v} choca con tus cambios. Claude los está adaptando."
    ask_claude "$PROBLEM"
    candidate_is_sound || give_up codigo "Claude no pudo adaptarlos" "La Beta ${LATEST#v} choca con tus cambios ($PROBLEM)."
    result=0
    build_in_cloud "$TREE" "$LATEST" || result=$?
    [ $result = 0 ] || give_up codigo "Claude no pudo adaptarlos" "Tras su arreglo, la Beta ${LATEST#v} sigue fallando."
    log "Claude adaptó tus cambios a $LATEST."
fi

download_and_sign "$TARGET" || give_up instalar "no pude firmarla" "La compilación de ${TARGET#v} terminó, pero falló al firmarla."
if [ "$MODE" = --sin-instalar ]; then
    log "Lista sin instalar: $BUILT"
    exit 0
fi

promote_candidate || give_up instalar "cambios sin guardar" "Tu carpeta tiene cambios que chocan; la versión nueva está en la rama $CANDIDATE."
install_app || give_up instalar "no pude instalarla" "Permite a bash en Ajustes → Privacidad y seguridad → Gestión de apps."
app_rev "$REPO" "$BRANCH" >"$INSTALLED_REV"
rm -rf "$FAILURE" "$DOWNLOAD"
git -C "$REPO" push -q -f origin "$BRANCH" 2>/dev/null || log "No pude subir la rama $BRANCH a tu fork."
log "Listo: $APP_NAME ${TARGET#v} con tus cambios."
notify "Tinycast Mati" "Actualizada a ${TARGET#v} con tus cambios."
