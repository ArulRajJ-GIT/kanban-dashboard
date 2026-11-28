pipeline {
    agent any

    environment {
        DOCKER_IMAGE = "<YOUR-DOCKERHUB-USERNAME>/kanban-dashboard"
        CONTAINER_NAME = "kanban-app"
        APP_PORT = "8081"
        IMAGE_TAG = "${BUILD_NUMBER}"
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.GIT_SHORT_SHA = sh(script: "git rev-parse --short HEAD", returnStdout: true).trim()
                }
            }
        }

        stage('Docker Build & Tag') {
            steps {
                sh """
                    docker build -t ${DOCKER_IMAGE}:${IMAGE_TAG} -t ${DOCKER_IMAGE}:${GIT_SHORT_SHA} .
                """
            }
        }

        stage('Registry Login & Push') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub-creds', usernameVariable: 'DOCKER_USER', passwordVariable: 'DOCKER_PASS')]) {
                    sh """
                        echo "\$DOCKER_PASS" | docker login -u "\$DOCKER_USER" --password-stdin
                        docker push ${DOCKER_IMAGE}:${IMAGE_TAG}
                        docker push ${DOCKER_IMAGE}:${GIT_SHORT_SHA}
                    """
                }
            }
        }

        stage('Deploy & Health Check') {
            steps {
                sh """
                    # Save current running image tag for rollback if needed
                    PREV_IMAGE=\$(docker inspect --format='{{.Config.Image}}' ${CONTAINER_NAME} 2>/dev/null || echo "")
                    echo "\$PREV_IMAGE" > .prev_image

                    # Stop old container if running and start new container with resource limits
                    docker stop ${CONTAINER_NAME} 2>/dev/null || true
                    docker rm ${CONTAINER_NAME} 2>/dev/null || true

                    docker run -d \
                      --name ${CONTAINER_NAME} \
                      --restart unless-stopped \
                      --memory="512m" \
                      --cpus="0.5" \
                      -p ${APP_PORT}:${APP_PORT} \
                      ${DOCKER_IMAGE}:${IMAGE_TAG}

                    # Wait for Docker HEALTHCHECK and curl verification
                    sleep 10
                    HEALTH=\$(docker inspect --format='{{.State.Health.Status}}' ${CONTAINER_NAME})
                    echo "Container health status: \$HEALTH"
                    curl -f http://127.0.0.1:${APP_PORT}/
                """
            }
        }
    }

    post {
        failure {
            sh """
                echo "Deployment failed. Attempting rollback..."
                PREV_IMAGE=\$(cat .prev_image 2>/dev/null || echo "")
                if [ -n "\$PREV_IMAGE" ]; then
                    docker stop ${CONTAINER_NAME} 2>/dev/null || true
                    docker rm ${CONTAINER_NAME} 2>/dev/null || true
                    docker run -d --name ${CONTAINER_NAME} --restart unless-stopped --memory="512m" --cpus="0.5" -p ${APP_PORT}:${APP_PORT} "\$PREV_IMAGE"
                    echo "Rolled back to \$PREV_IMAGE"
                fi
            """
        }
        always {
            sh "docker logout || true"
        }
    }
}
