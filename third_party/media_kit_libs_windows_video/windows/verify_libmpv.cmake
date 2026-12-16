if(NOT DEFINED MPV_DLL OR NOT EXISTS "${MPV_DLL}")
  message(FATAL_ERROR "libmpv verification input is missing: ${MPV_DLL}")
endif()
if(NOT DEFINED MPV_IMPORT_LIBRARY OR NOT EXISTS "${MPV_IMPORT_LIBRARY}")
  message(FATAL_ERROR
    "libmpv import library is missing: ${MPV_IMPORT_LIBRARY}"
  )
endif()

file(STRINGS "${MPV_DLL}" MPV_STRINGS)
string(JOIN "\n" MPV_TEXT ${MPV_STRINGS})

file(STRINGS "${MPV_IMPORT_LIBRARY}" MPV_IMPORT_STRINGS)
string(JOIN "\n" MPV_IMPORT_TEXT ${MPV_IMPORT_STRINGS})

set(REQUIRED_ABI_SYMBOLS
  "mpv_create"
  "mpv_initialize"
  "mpv_command"
  "mpv_set_wakeup_callback"
  "mpv_render_context_create"
  "mpv_render_context_set_update_callback"
  "mpv_render_context_render"
  "mpv_render_context_free"
)

foreach(REQUIRED_ABI_SYMBOL IN LISTS REQUIRED_ABI_SYMBOLS)
  string(FIND "${MPV_IMPORT_TEXT}" "${REQUIRED_ABI_SYMBOL}" MATCH_INDEX)
  if(MATCH_INDEX EQUAL -1)
    message(FATAL_ERROR
      "libmpv import library is missing MediaKit ABI symbol: ${REQUIRED_ABI_SYMBOL}"
    )
  endif()
endforeach()

set(REQUIRED_STRINGS
  "secondary-sid"
  "secondary-sub-scale"
  "hwdec-extra-frames"
  "audio-spdif"
  "Server ignored range request at offset"
  "read interrupted:"
)

foreach(REQUIRED_STRING IN LISTS REQUIRED_STRINGS)
  string(FIND "${MPV_TEXT}" "${REQUIRED_STRING}" MATCH_INDEX)
  if(MATCH_INDEX EQUAL -1)
    message(FATAL_ERROR
      "Bundled libmpv is missing required capability marker: ${REQUIRED_STRING}"
    )
  endif()
endforeach()

message(STATUS
  "Verified Cove libmpv MediaKit ABI and capability markers in ${MPV_DLL}"
)
