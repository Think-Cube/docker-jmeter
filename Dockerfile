FROM eclipse-temurin:21-jre-alpine@sha256:5d7689f47d670aca766b9503a70bccc2d73b4eb9221ae8f714ae958313c4ce70 AS download

SHELL ["/bin/ash", "-o", "pipefail", "-c"]

ARG JMETER_VERSION=5.6.3
ARG JMETER_SHA512=5978a1a35edb5a7d428e270564ff49d2b1b257a65e17a759d259a9283fc17093e522fe46f474a043864aea6910683486340706d745fcdf3db1505fd71e689083

# FreeMarker renders the HTML report; the version JMeter ships has a critical vulnerability.
ARG FREEMARKER_VERSION=2.3.35
ARG FREEMARKER_SHA512=3707d3315477ff49f409dee5aeb6328c426cddb56b9cc96e88d366e292b0fe495b5c7c4893409f059c2d2d51b0ef744e8a5107a6dbd286c5f186ebebc767cc2a

ADD https://archive.apache.org/dist/jmeter/binaries/apache-jmeter-${JMETER_VERSION}.tgz /tmp/jmeter.tgz
ADD https://repo1.maven.org/maven2/org/freemarker/freemarker/${FREEMARKER_VERSION}/freemarker-${FREEMARKER_VERSION}.jar /tmp/freemarker.jar

# The documentation and Ant extras are two thirds of the archive and unused in a container.
# Tika (Document text extraction) and the Neo4j driver (Bolt sampler) have critical
# vulnerabilities that no version JMeter can load fixes, so they are left out.
RUN echo "${JMETER_SHA512}  /tmp/jmeter.tgz" | sha512sum -c - && \
    echo "${FREEMARKER_SHA512}  /tmp/freemarker.jar" | sha512sum -c - && \
    mkdir /opt/jmeter && \
    tar -xzf /tmp/jmeter.tgz -C /opt/jmeter --strip-components=1 && \
    rm -rf /opt/jmeter/docs /opt/jmeter/printable_docs /opt/jmeter/extras /opt/jmeter/bin/examples && \
    find /opt/jmeter/bin \( -name '*.bat' -o -name '*.cmd' \) -delete && \
    rm /opt/jmeter/lib/freemarker-*.jar \
       /opt/jmeter/lib/tika-*.jar \
       /opt/jmeter/lib/neo4j-java-driver-*.jar \
       /opt/jmeter/lib/ext/ApacheJMeter_bolt.jar && \
    install -m 644 /tmp/freemarker.jar "/opt/jmeter/lib/freemarker-${FREEMARKER_VERSION}.jar"

FROM eclipse-temurin:21-jre-alpine@sha256:5d7689f47d670aca766b9503a70bccc2d73b4eb9221ae8f714ae958313c4ce70

LABEL org.opencontainers.image.title="jmeter" \
      org.opencontainers.image.description="Apache JMeter on Java 21 for non-GUI and distributed load tests, in a non-root image" \
      org.opencontainers.image.vendor="Think-Cube" \
      org.opencontainers.image.authors="contact@thinkcube.dev" \
      org.opencontainers.image.licenses="MIT"

ENV LANG=C.UTF-8 \
    JMETER_HOME=/opt/jmeter \
    PATH=/opt/jmeter/bin:$PATH \
    HEAP="-XX:MaxRAMPercentage=75.0 -XX:MaxMetaspaceSize=256m"

# The upgrade is what lets the weekly rebuild pick up security patches
# while the base image stays pinned by digest.
RUN apk upgrade --no-cache

COPY --from=download /opt/jmeter /opt/jmeter
COPY user.properties /opt/jmeter/bin/user.properties

RUN addgroup -S -g 10001 app && \
    adduser -S -D -u 10001 -G app -h /work app && \
    install -d -o app -g app /work

WORKDIR /work

USER 10001:10001

# 1099: jmeter-server registry, 50000: jmeter-server objects, 60001-60002: results sent back to the controller.
EXPOSE 1099 50000 60001 60002

CMD ["jmeter", "--version"]
