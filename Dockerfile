# Stage 1: Build the Java application
FROM maven:3.9.0-eclipse-temurin-8 AS build

WORKDIR /build

COPY pom.xml .
COPY src ./src

RUN mvn -B clean package -DskipTests

# Stage 2: Run the application
FROM tomcat:9-jre8-temurin-jammy

# Create an unprivileged user, and let it write only where Tomcat and
# the application need to: logs, temp, work, webapps and uploaded files.
RUN rm -rf /usr/local/tomcat/webapps/* \
    && groupadd --gid 10001 tomcat \
    && useradd --uid 10001 --gid tomcat --no-create-home --shell /usr/sbin/nologin tomcat \
    && mkdir -p /usr/local/tomcat/tmpFiles /usr/local/tomcat/conf/Catalina \
    && cd /usr/local/tomcat \
    && chown -R tomcat:tomcat logs temp work webapps tmpFiles conf/Catalina

COPY --from=build --chown=tomcat:tomcat /build/target/vprofile-v2.war /usr/local/tomcat/webapps/ROOT.war

USER tomcat

EXPOSE 8080
