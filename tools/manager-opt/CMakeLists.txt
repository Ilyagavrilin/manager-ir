add_llvm_executable(manager-opt manager-opt.cpp)

llvm_update_compile_flags(manager-opt)

target_link_libraries(manager-opt PRIVATE
  # Our dialects and passes
  MLIRManagerDialect
  MLIRManagerPasses
  MLIRWorkerDialect
  MLIRJiraDialect

  # MLIR core
  MLIRIR
  MLIRPass
  MLIRSupport
  MLIRParser
  MLIRTransformUtils
  MLIROptLib          # mlir::MlirOptMain for the CLI boilerplate
  MLIRFuncDialect
  MLIRFuncTransforms

  # LLVM support
  LLVMSupport
)

install(TARGETS manager-opt RUNTIME DESTINATION bin)
