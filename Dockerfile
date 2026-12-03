
# ==========================================
# Stage 1: Maven Build
# ==========================================

FROM maven:3.9-eclipse-temurin-17 AS build

WORKDIR /src

COPY pom.xml .

RUN mvn -B dependency:go-offline

COPY src ./src

RUN mvn -B -DskipTests package

# ==========================================
# Stage 2: Application Runtime
# ==========================================

FROM eclipse-temurin:17-jre-jammy

# Apply available operating system updates
RUN apt-get update \
    && apt-get upgrade -y \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=build --chown=10001:10001 \
    /src/target/assessment-app-1.0.0.jar app.jar

USER 10001:10001

EXPOSE 8080

ENTRYPOINT ["java", "-XX:MaxRAMPercentage=70.0", "-jar", "/app/app.jar"]
