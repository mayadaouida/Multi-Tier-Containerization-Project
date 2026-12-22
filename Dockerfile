# Stage 1: Build the Java application
FROM maven:3.9.0-eclipse-temurin-8 AS build

WORKDIR /build

COPY pom.xml .
COPY src ./src

RUN mvn -B clean package -DskipTests

# Stage 2: Run the application
FROM tomcat:9-jre8-temurin-jammy

RUN rm -rf /usr/local/tomcat/webapps/*

COPY --from=build /build/target/vprofile-v2.war /usr/local/tomcat/webapps/ROOT.war

EXPOSE 8080
