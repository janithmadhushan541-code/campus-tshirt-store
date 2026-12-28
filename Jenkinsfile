pipeline {
    agent {
        label 'rootless-docker-agent'
    }

    options {
        timestamps()
        disableConcurrentBuilds()
    }

    environment {
        IMAGE_REPO = 'chathura5716/campus-tshirt-store'
        AZURE_HOST = '172.198.59.148'
        AZURE_KNOWN_HOSTS = '/home/user/.ssh/campus_azure_known_hosts'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
                script {
                    // Unique per build, so a rollback always finds the old image.
                    env.APP_VERSION = env.BUILD_NUMBER + '-' +
                        sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
                    echo "Version: ${env.APP_VERSION}"
                }
            }
        }

        stage('Verify Project Files') {
            steps {
                sh '''
                    set -eu
                    test -f client/Dockerfile
                    test -f server/Dockerfile
                    test -f docker-compose.yml
                    test -f docker-compose.test.yml
                    test -f docker-compose.prod.yml
                    test -f scripts/deploy.sh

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

        stage('Start Test Environment') {
            steps {
                sh '''
                    docker compose -p campus-test -f docker-compose.test.yml up -d --build

                    sleep 10

                    curl -f --retry 15 --retry-delay 3 --retry-all-errors --max-time 10 http://localhost:5001/api/health
                '''
            }
        }

        stage('Seed Test Data') {
            steps {
                sh '''
                    set -eu

                    docker compose -p campus-test -f docker-compose.test.yml exec -T mongo-test mongosh campus_tee_test --quiet --eval '
                        db.products.updateOne(
                            { name: "CI Test T-Shirt" },
                            {
                                $set: {
                                    name: "CI Test T-Shirt",
                                    description: "Product for automated testing",
                                    category: "Campus",
                                    price: 1500,
                                    image: "",
                                    sizes: ["S", "M", "L", "XL"],
                                    stock: 100,
                                    featured: false,
                                    updatedAt: new Date()
                                },
                                $setOnInsert: {
                                    createdAt: new Date()
                                }
                            },
                            { upsert: true }
                        )
                    '

                    echo "Test Product Seeded Successfully"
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

                    set +x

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

        stage('Automated Order Testing') {
            steps {
                sh '''
                    set -eu

                    echo "Getting test product..."

                    PRODUCT=$(curl -fsS http://localhost:5001/api/products)

                    ORDER_DATA=$(echo "$PRODUCT" | python3 -c '
import json, sys
products = json.load(sys.stdin)
p = next((p for p in products if p["stock"] > 0 and p["sizes"]), None)
assert p is not None, "No available test products"

print(json.dumps({
    "customer": {
        "name": "Test Customer",
        "email": "order@example.com",
        "phone": "0700000000",
        "campus": "University of Ruhuna"
    },
    "items": [{
        "productId": p["_id"],
        "size": p["sizes"][0],
        "quantity": 1
    }]
}))
')

                    echo "Testing Order Creation..."

                    RESPONSE=$(mktemp)
                    trap 'rm -f "$RESPONSE"' EXIT

                    STATUS=$(curl -sS -o "$RESPONSE" -w "%{http_code}" \
                        -X POST http://localhost:5001/api/orders \
                        -H "Content-Type: application/json" \
                        -d "$ORDER_DATA")

                    test "$STATUS" = "201"

                    ORDER_ID=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["orderId"])' "$RESPONSE")

                    echo "Order Creation Test Passed"

                    echo "Testing Order Retrieval..."

                    curl -fsS -o /dev/null \
                        http://localhost:5001/api/orders/$ORDER_ID

                    echo "Order Retrieval Test Passed"

                    echo "Testing Invalid Order..."

                    STATUS=$(curl -sS -o /dev/null -w "%{http_code}" \
                        -X POST http://localhost:5001/api/orders \
                        -H "Content-Type: application/json" \
                        -d '{}')

                    test "$STATUS" = "400"

                    echo "Invalid Order Validation Passed"
                '''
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
                        set -eu

                        export DOCKER_CONFIG=$(mktemp -d)
                        export DOCKER_HOST=unix:///run/user/1001/docker.sock
                        trap 'rm -rf "$DOCKER_CONFIG"' EXIT

                        set +x

                        echo "$DH_TOKEN" | docker login -u "$DH_USER" --password-stdin

                        set -x

                        for PART in client server; do
                            docker tag "campus-tshirt-store-$PART:latest" "$IMAGE_REPO:$PART-$APP_VERSION"
                            docker tag "campus-tshirt-store-$PART:latest" "$IMAGE_REPO:$PART"
                            docker push "$IMAGE_REPO:$PART-$APP_VERSION"
                            docker push "$IMAGE_REPO:$PART"
                        done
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
                    set -eu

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

        stage('Deploy to Azure Production') {
            when {
                expression { env.BRANCH_NAME == 'main' || env.GIT_BRANCH in ['main', 'origin/main'] }
            }
            options {
                timeout(time: 15, unit: 'MINUTES')
            }
            steps {
                withCredentials([sshUserPrivateKey(
                    credentialsId: 'azure-ssh-credentials',
                    keyFileVariable: 'SSH_KEY',
                    usernameVariable: 'SSH_USER'
                )]) {
                    sh '''
                        set -eu

                        set -- -i "$SSH_KEY" \
                            -o IdentitiesOnly=yes \
                            -o BatchMode=yes \
                            -o ConnectTimeout=15 \
                            -o ServerAliveInterval=15 \
                            -o StrictHostKeyChecking=yes \
                            -o HostKeyAlgorithms=ssh-ed25519 \
                            -o UserKnownHostsFile="$AZURE_KNOWN_HOSTS"

                        scp "$@" docker-compose.prod.yml \
                            "$SSH_USER@$AZURE_HOST:campus-store/docker-compose.prod.yml.new"
                        scp "$@" scripts/deploy.sh "$SSH_USER@$AZURE_HOST:campus-store/deploy.sh"

                        # Rolls back by itself and exits non-zero if the new version is unhealthy.
                        ssh "$@" "$SSH_USER@$AZURE_HOST" "bash campus-store/deploy.sh $APP_VERSION"
                    '''
                }
            }
        }

        stage('Verify Azure Production') {
            when {
                expression { env.BRANCH_NAME == 'main' || env.GIT_BRANCH in ['main', 'origin/main'] }
            }
            steps {
                sh '''
                    set -eu
                    for URL_PATH in / /api/health /api/products; do
                        curl -fsS -o /dev/null --retry 5 --retry-delay 3 --retry-all-errors --max-time 10 \
                            "http://$AZURE_HOST$URL_PATH"
                        echo "OK: $URL_PATH"
                    done
                '''
            }
        }
    }

    post {
        always {
            sh '''
                docker compose -p campus-test -f docker-compose.test.yml down -v --remove-orphans
            '''
        }

        success {
            echo 'All CI/CD pipeline stages completed successfully.'
        }

        failure {
            echo 'Pipeline failed. Check Jenkins Console Output.'
        }
    }
}
