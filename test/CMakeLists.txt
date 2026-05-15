configure_lit_site_cfg(
  ${CMAKE_CURRENT_SOURCE_DIR}/lit.site.cfg.py.in
  ${CMAKE_CURRENT_BINARY_DIR}/lit.site.cfg.py
  MAIN_CONFIG ${CMAKE_CURRENT_SOURCE_DIR}/lit.cfg.py
)

set(MANAGER_MLIR_TEST_DEPENDS
  manager-opt
  FileCheck
)

add_lit_testsuite(check-manager-mlir "Running manager-mlir tests"
  ${CMAKE_CURRENT_BINARY_DIR}
  DEPENDS ${MANAGER_MLIR_TEST_DEPENDS}
)
