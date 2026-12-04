# Built from the repository root: the server compiles the stubs from
# contracts/proto/ and contracts/openapi/, so the context has to include
# both.

FROM node:26.13.1-slim@sha256:e6bedef217677b276c591795e169840edd9096dbf13f29df8ef8d1856b8820bc AS contract
# Node 25 stopped bundling Corepack, so it comes from npm.
RUN npm install --global corepack@0.36.0 && corepack enable
# Bundles the contract that the server compiles its stubs from. Corepack
# reads the pinned pnpm version from the working directory.
WORKDIR /src/contracts/openapi
COPY contracts/openapi ./
RUN pnpm install --frozen-lockfile && pnpm exec redocly bundle openapi.yaml --output ../openapi.yaml

FROM gradle:9.9.2-jdk25@sha256:a16370cdf4fab2bdec80810ba7f7d577fc2ce86eb1332b067031fcc19d947ed5 AS build
WORKDIR /src
COPY contracts/proto contracts/proto
COPY --from=contract /src/contracts/openapi.yaml contracts/openapi.yaml
COPY platform/server platform/server
RUN --mount=type=cache,target=/cache/gradle \
    GRADLE_USER_HOME=/cache/gradle gradle --no-daemon -p platform/server bootJar

FROM eclipse-temurin:25.0.5_8-jre@sha256:945247f9d092703e0c6be92243ef3c51640229e23ab34d353c8dcdc73e6cd4e6
COPY --from=build /src/platform/server/build/libs/jjforge-server-*.jar /app/jjforge-server.jar
EXPOSE 8080
USER 65532
ENTRYPOINT ["java", "-jar", "/app/jjforge-server.jar"]
