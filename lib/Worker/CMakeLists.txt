add_mlir_library(MLIRWorkerDialect
  WorkerDialect.cpp
  WorkerOps.cpp
  WorkerTypes.cpp

  ADDITIONAL_HEADER_DIRS
    ${PROJECT_SOURCE_DIR}/include/Worker

  DEPENDS
    MLIRWorkerDialectIncGen

  LINK_LIBS PUBLIC
    MLIRIR
    MLIRSupport
)
