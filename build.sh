
#!/bin/bash
set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SUCCESS=()
FAILED=()
SKIPPED=()

COMPILATION_TARGET="main" # main.tex

build_latex() {
    local DIR="$1/$2"
    local TYPE="$2"

    local TEX_DIR="$ROOT/$DIR/$COMPILATION_TARGET"

    LOG_FILE="$(mktemp)"

    local BUILD_STATUS

    if [[ "$TYPE" == "presentation" ]]; then
        sudo docker run --rm \
            -v "$ROOT:/data" \
            -w "/data/$DIR" \
            blang/latex \
            bash -c '
                (sleep 5; printf "\n") | script -q -c "pdflatex -interaction=errorstopmode main.tex" /dev/null
                echo "PHASE_1_OK"
            ' \
            2> "$LOG_FILE" |
            while IFS= read -r PHASE; do
                case "$PHASE" in
                    PHASE_1_OK) echo "[$DIR] 1/1 (100%)" ;;
                esac
            done

        BUILD_STATUS=${PIPESTATUS[0]}

    elif [[ "$TYPE" == "dissertation" ]]; then
        sudo docker run --rm \
            -v "$ROOT:/data" \
            -w "/data/$DIR" \
            blang/latex \
            bash -c '
                set -e

                pdflatex -interaction=nonstopmode -halt-on-error main.tex > /tmp/latex1.log 2>&1
                echo "PHASE_1_OK"

                bibtex main > /tmp/bibtex.log 2>&1
                echo "PHASE_2_OK"

                pdflatex -interaction=nonstopmode -halt-on-error main.tex > /tmp/latex2.log 2>&1

                pdflatex -interaction=nonstopmode -halt-on-error main.tex > /tmp/latex3.log 2>&1
                echo "PHASE_3_OK"
            ' \
            2> "$LOG_FILE" |
            while IFS= read -r PHASE; do
                case "$PHASE" in
                    PHASE_1_OK) echo "[$DIR] 1/3 (33%)" ;;
                    PHASE_2_OK) echo "[$DIR] 2/3 (67%)" ;;
                    PHASE_3_OK) echo "[$DIR] 3/3 (100%)" ;;
                esac
            done

        BUILD_STATUS=${PIPESTATUS[0]}
    fi

    if [[ $BUILD_STATUS -ne 0 ]]; then
        echo "[ERROR] $DIR - compilation failed"
        echo "---- Error details ----"
        cat "$LOG_FILE"
        echo "-----------------------"

        rm -f "$LOG_FILE"
        return 1
    fi

    if [[ ! -s "${TEX_DIR%.tex}.pdf" ]]; then
        echo "[ERROR] $DIR - PDF was not generated"
        rm -f "$LOG_FILE"
        return 1
    fi

    rm -f "$LOG_FILE"
    return 0
}

main() {
    local COMPILATION_TYPES=("dissertation" "presentation")

    # Loop through languages
    for DIR_FILE in "$ROOT"/*-*; do
        DIR="$(basename "$DIR_FILE")"
        LANG="${DIR%%-*}"

        echo
        echo "========== $DIR =========="

        for TYPE in "${COMPILATION_TYPES[@]}"; do
            if [[ -f "$DIR_FILE/$TYPE/$COMPILATION_TARGET.tex" ]]; then

                if build_latex "$DIR" "$TYPE"; then
                    OUTPUT="$ROOT/tasic2026blockchain_${LANG}_${TYPE}.pdf"

                    if cp "$DIR_FILE/$TYPE/${COMPILATION_TARGET}.pdf" "$OUTPUT"; then
                        rm -f "$DIR_FILE/$TYPE/${COMPILATION_TARGET}.pdf"
                        echo "[SUCCESS] $(basename "$OUTPUT")"
                        echo
                        SUCCESS+=("$DIR/$TYPE")
                    else
                        echo "[ERROR] $DIR/$TYPE - failed to copy PDF"
                        FAILED+=("$DIR/$TYPE")
                    fi

            else
                echo "[SKIP] $DIR/$TYPE - main.tex not found"
                SKIPPED+=("$DIR/dissertation")
            fi

            else
                echo "[SKIP] $DIR/$TYPE - $COMPILATION_TARGET not found"
                SKIPPED+=("$DIR/$TYPE")
            fi
        done

    done
}

main