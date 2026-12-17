string(REPLACE "\\" "\\\\" ESCAPED_DLL "${DLL_PATH}")
file(WRITE "${OUT_RC}" "101 RCDATA \"${ESCAPED_DLL}\"\n")
