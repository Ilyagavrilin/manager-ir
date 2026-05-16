add_llvm_executable(manager-opt manager-opt.cpp)

llvm_update_compile_flags(manager-opt)

target_link_libraries(manager-opt PRIVATE
  # Our dialects and passes
  MLIRManagerDialect
  MLIRManagerPasses
  MLIRWorkerDialect
  MLIRJiraDialect

  # MLIR tool infrastructure (transitively pulls in Pass, IR, Support, Parser, etc.)
  MLIROptLib
  MLIRFuncDialect
)

install(TARGETS manager-opt RUNTIME DESTINATION bin)
