pipeline {
    agent any

    environment {
        DOCKER_IMAGE   = "arulseba1993/kanban-dashboard"
        CONTAINER_NAME = "kanban-app"
        GREEN_NAME     = "kanban-app-new"
        APP_PORT       = "8081"
        TEMP_PORT      = "8082"
        IMAGE_TAG      = "${BUILD_NUMBER}"
    }

    stages {
        stage('1. Checkout Source') {
            steps {
                checkout scm
                script {
                    env.GIT_SHORT_SHA = sh(script: "git rev-parse --short HEAD", returnStdout: true).trim()
                }
            }
        }

        stage('2. Docker Build & Tag') {
            steps {
                sh """
                    docker build \
                      -t ${DOCKER_IMAGE}:${IMAGE_TAG} \
                      -t ${DOCKER_IMAGE}:${GIT_SHORT_SHA} .
                """
            }
        }

        stage('3. Registry Login & Push') {
            steps {
                withCredentials([usernamePassword(
                    credentialsId: 'dockerhub-creds',
                    usernameVariable: 'DOCKER_USER',
                    passwordVariable: 'DOCKER_PASS'
                )]) {
                    sh """
                        echo "\$DOCKER_PASS" | docker login -u "\$DOCKER_USER" --password-stdin
                        docker push ${DOCKER_IMAGE}:${IMAGE_TAG}
                        docker push ${DOCKER_IMAGE}:${GIT_SHORT_SHA}
                    """
                }
            }
        }

        stage('4. Deploy to EC2') {
            steps {
                sh """
                    # Record currently running image for rollback safety
                    PREV_IMAGE=\$(docker inspect --format='{{.Config.Image}}' ${CONTAINER_NAME} 2>/dev/null || echo "")
                    echo "\$PREV_IMAGE" > .prev_image

                    # Remove any leftover staging container
                    docker rm -f ${GREEN_NAME} 2>/dev/null || true

                    # Start new container alongside old one on TEMP_PORT (zero-downtime blue-green)
                    docker run -d \
                      --name ${GREEN_NAME} \
                      --restart unless-stopped \
                      --memory="512m" \
                      --cpus="0.5" \
                      -p ${TEMP_PORT}:8081 \
                      ${DOCKER_IMAGE}:${IMAGE_TAG}
                """
            }
        }

        stage('5. Health Check New Container') {
            steps {
                sh """
                    # Wait for Docker HEALTHCHECK to report healthy (up to 45s)
                    for i in \$(seq 1 9); do
                        STATUS=\$(docker inspect --format='{{.State.Health.Status}}' ${GREEN_NAME} 2>/dev/null || echo "starting")
                        echo "Attempt \$i: ${GREEN_NAME} health status = \$STATUS"
                        if [ "\$STATUS" = "healthy" ]; then
                            break
                        fi
                        sleep 5
                    done

                    if [ "\$STATUS" != "healthy" ]; then
                        echo "ERROR: New container failed Docker HEALTHCHECK (status: \$STATUS)"
                        exit 1
                    fi

                    # Verify HTTP endpoint responds cleanly
                    curl -f -I http://127.0.0.1:${TEMP_PORT}/

                    # Cut over traffic: stop old container and bind new image to production port
                    docker rm -f ${CONTAINER_NAME} 2>/dev/null || true
                    docker rm -f ${GREEN_NAME} 2>/dev/null || true
                    docker run -d \
                      --name ${CONTAINER_NAME} \
                      --restart unless-stopped \
                      --memory="512m" \
                      --cpus="0.5" \
                      -p ${APP_PORT}:8081 \
                      ${DOCKER_IMAGE}:${IMAGE_TAG}

                    sleep 5
                    curl -f -I http://127.0.0.1:${APP_PORT}/
                """
            }
        }
    }

    post {
        success {
            sh """
                echo "Deployment succeeded! Active image: ${DOCKER_IMAGE}:${IMAGE_TAG}"
                docker ps --filter "name=${CONTAINER_NAME}"
            """
        }
        failure {
            sh """
                echo "Pipeline failed! Cleaning up failed staging container and verifying rollback..."
                docker rm -f ${GREEN_NAME} 2>/dev/null || true

                PREV_IMAGE=\$(cat .prev_image 2>/dev/null || echo "")
                RUNNING=\$(docker inspect --format='{{.State.Running}}' ${CONTAINER_NAME} 2>/dev/null || echo "false")

                if [ "\$RUNNING" != "true" ] && [ -n "\$PREV_IMAGE" ]; then
                    echo "Restoring previous stable image: \$PREV_IMAGE"
                    docker run -d \
                      --name ${CONTAINER_NAME} \
                      --restart unless-stopped \
                      --memory="512m" \
                      --cpus="0.5" \
                      -p ${APP_PORT}:8081 \
                      "\$PREV_IMAGE"
                else
                    echo "Previous container (${CONTAINER_NAME}) remained live and unaffected."
                fi
            """
        }
        always {
            sh "docker logout || true"
        }
    }
}
