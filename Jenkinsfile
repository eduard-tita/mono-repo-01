pipeline {
  agent any

  tools {
    maven 'Maven 3.9'
    jdk 'Java 17'
  }

  options {
    buildDiscarder logRotator(
      artifactDaysToKeepStr: '',
      artifactNumToKeepStr: '',
      daysToKeepStr: '1',
      numToKeepStr: '5'
    )
  }

  stages {
    // Builds java-project, js-project (npm ci) and dotnet-project (dotnet restore/build).
    // Requires Node.js 18+ and the .NET 8 SDK on the agent's PATH.
    stage('Build') {
      steps {
        sh 'mvn -B -V -e -U clean package'
      }
    }

    stage('Policy') {
      steps {
        script {
          nexusPolicyEvaluation(
            enableDebugLogging: false,
            iqStage: 'build',
            iqApplication: 'mono-repo-01',
            iqScanPatterns: [
              [scanPattern: 'java-project/target/java-project-*-dist.zip'],
              [scanPattern: 'js-project/package-lock.json'],
              [scanPattern: 'dotnet-project/UmbracoTestApp/bin/Debug/net8.0/**']
            ],
            reachability: [
              logLevel: 'INFO',
              javaAnalysis: [
                enable: true,
                entrypointStrategy: 'JAVA_MAIN',
                includes: [
                  [pattern: 'java-project/target/java-project-*-dist.zip']
                ],
                namespaces: [
                  [namespace: 'org.sonatype.examples.monorepo']
                ]
              ],
              jsAnalysis: [
                enable: true,
                projectDirectory: 'js-project',
                sourceFiles: [
                  [pattern: 'index.js']
                ]
              //],
              //dotNetAnalysis: [
              //  enable: true,
              //  entrypointStrategy: 'CONCRETE',
              //  namespaces: [
              //    [namespace: 'UmbracoTestApp']
              //  ]
              ]
            ]
          )
        }
      }
    }
  }
}
