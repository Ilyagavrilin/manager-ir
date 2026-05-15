add_mlir_library(MLIRJiraDialect
  JiraDialect.cpp
  JiraOps.cpp
  JiraTypes.cpp

  ADDITIONAL_HEADER_DIRS
    ${PROJECT_SOURCE_DIR}/include/Jira

  DEPENDS
    MLIRJiraDialectIncGen

  LINK_LIBS PUBLIC
    MLIRIR
    MLIRSupport
)
