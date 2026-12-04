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
        stage('Push Docker Images') {
    steps {
        withCredentials([usernamePassword(
            credentialsId: 'dockerhub-credentials',
            usernameVariable: 'DH_USER',
            passwordVariable: 'DH_TOKEN'
        )]) {
            sh '''
                export DOCKER_CONFIG=$(mktemp -d)
                trap 'rm -rf "$DOCKER_CONFIG"' EXIT

                echo "$DH_TOKEN" | docker login -u "$DH_USER" --password-stdin

                docker tag campus-tshirt-store-client:latest chathura5716/campus-tshirt-store:client

                docker tag campus-tshirt-store-server:latest chathura5716/campus-tshirt-store:server

                docker push chathura5716/campus-tshirt-store:client

                docker push chathura5716/campus-tshirt-store:server
            '''
        }
    }
}
                stage('Deploy Application') {
            steps {
                sh 'docker compose up -d'
            }
        }
        stage('Application Health Check') {
    steps {
        sh '''
            curl -f --retry 5 --retry-delay 3 --retry-connrefused http://localhost:5173
        '''
    }
}
        stage('Backend API Testing') {
    steps {
        sh '''
            curl -f --retry 5 --retry-delay 3 --retry-connrefused http://localhost:5000/api/products
        '''
    }
}
        stage('Authentication Testing') {
    steps {
        sh '''
            STATUS=$(curl -sS -o /dev/null -w "%{http_code}" \
            -X POST http://localhost:5000/api/auth/register \
            -H "Content-Type: application/json" \
            -d '{}')

            test "$STATUS" = "400"

            STATUS=$(curl -sS -o /dev/null -w "%{http_code}" \
            -X POST http://localhost:5000/api/auth/login \
            -H "Content-Type: application/json" \
            -d '{}')

            test "$STATUS" = "400"

            echo "Authentication validation tests passed"
        '''
    }
}
    stage('Start Test Environment') {
    steps {
        sh '''
            docker compose -p campus-test -f docker-compose.test.yml up -d --build

            sleep 10

            curl -f --retry 15 --retry-delay 3 --retry-all-errors --max-time 10 http://localhost:5001/api/health
        '''
    }
}
        stage('Functional Authentication Tests') {
    steps {
        sh '''
            set -eu

            EMAIL="test-${BUILD_NUMBER}@example.com"
            PASSWORD="TestPassword123"

            echo "Testing Registration..."

            STATUS=$(curl -sS -o /tmp/register-response-${BUILD_NUMBER}.json -w "%{http_code}" \
                -X POST http://localhost:5001/api/auth/register \
                -H "Content-Type: application/json" \
                -d "{\\"name\\":\\"Test User\\",\\"email\\":\\"$EMAIL\\",\\"password\\":\\"$PASSWORD\\"}")

            test "$STATUS" = "201"
            echo "Registration Test Passed"

            echo "Testing Login..."

            STATUS=$(curl -sS -o /tmp/login-response-${BUILD_NUMBER}.json -w "%{http_code}" \
                -X POST http://localhost:5001/api/auth/login \
                -H "Content-Type: application/json" \
                -d "{\\"email\\":\\"$EMAIL\\",\\"password\\":\\"$PASSWORD\\"}")

            test "$STATUS" = "200"
            echo "Login Test Passed"

            TOKEN=$(python3 -c "import json; print(json.load(open('/tmp/login-response-${BUILD_NUMBER}.json'))['token'])")

            echo "Testing JWT Authentication..."

            curl -fsS -o /dev/null \
                http://localhost:5001/api/auth/me \
                -H "Authorization: Bearer $TOKEN"

            echo "JWT Authentication Test Passed"

            rm -f /tmp/register-response-${BUILD_NUMBER}.json /tmp/login-response-${BUILD_NUMBER}.json
        '''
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
