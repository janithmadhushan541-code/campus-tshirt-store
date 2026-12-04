pipeline {
    agent {
    label 'rootless-docker-agent'
}

    options {
        timestamps()
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Verify Project Files') {
            steps {
                sh '''
                    set -eu
                    test -f client/Dockerfile
                    test -f server/Dockerfile
                    test -f docker-compose.yml
                    echo "Required Docker configuration files found."
                '''
            }
        }

        stage('Check Docker Availability') {
            steps {
                sh '''
                    set -eu
                    docker --version
                    docker info > /dev/null
                    echo "Jenkins can access the Docker daemon."
                '''
            }
        } 
        stage('Build Docker Images') {
    steps {
        sh 'docker compose build'
    }
}
                stage('Deploy Application') {
            steps {
                sh 'docker compose up -d'
            }
        }
    }

    post {
        success {
            echo 'Jenkins checkout and Docker access checks passed.'
        }
        failure {
            echo 'Pipeline checks failed. Inspect Console Output for Git, DNS, or Docker permissions errors.'
        }
    }
}
