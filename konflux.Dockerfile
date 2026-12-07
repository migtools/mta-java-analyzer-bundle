FROM registry.redhat.io/ubi10:latest AS artifacts
RUN dnf -y install tar unzip gzip && dnf -y clean all
COPY --chown=1001:0 . /workspace

RUN cp /cachi2/output/deps/generic/fernflower.jar /opt/fernflower.jar
RUN cp /cachi2/output/deps/generic/java-analyzer-bundle.core.jar /opt/java-analyzer-bundle.core.jar

WORKDIR /maven-index-data
RUN cp /cachi2/output/deps/generic/maven-index-data.zip /maven-index-data/maven-index-data.zip
RUN unzip maven-index-data.zip && rm -rf maven-index-data.zip

WORKDIR /jdtls
RUN cp /cachi2/output/deps/generic/jdtls-product.tar.gz /jdtls/jdtls-product.tar.gz
RUN tar -xvf jdtls-product.tar.gz --no-same-owner && chmod 755 /jdtls/bin/jdtls && rm -rf jdtls-product.tar.gz
# Replace the bundled jsoup and commons-codec jars with fixed versions
# (CVE-2026-75140, CVE-2026-119078). The jdt.ls distribution still ships
# the vulnerable versions and the build is hermetic, so the replacement
# jars are prefetched as cachi2 generic deps and swapped in here. Both
# are OSGi bundles with the same Bundle-SymbolicName, so updating the
# config.ini references is sufficient.
RUN rm -f /jdtls/plugins/org.jsoup_1.23.2.jar /jdtls/plugins/org.apache.commons.commons-codec_1.22.1.jar \
        && cp /cachi2/output/deps/generic/jsoup-1.24.1.jar /jdtls/plugins/org.jsoup_1.24.1.jar \
        && cp /cachi2/output/deps/generic/commons-codec-1.23.0.jar /jdtls/plugins/org.apache.commons.commons-codec_1.23.0.jar \
        && sed -i 's/org\.jsoup_1\.23\.2\.jar/org.jsoup_1.24.1.jar/g; s/org\.apache\.commons\.commons-codec_1\.22\.1\.jar/org.apache.commons.commons-codec_1.23.0.jar/g' /jdtls/config*/config.ini
RUN cp /workspace/jdtls-bin-override/jdtls.py /jdtls/bin/jdtls.py

FROM registry.redhat.io/ubi10:latest
RUN microdnf module enable maven:3.9 -y
# JDT.LS 1.63.0 (built on Eclipse 2026-09) requires a Java 25 runtime
RUN dnf -y install openssl python39 java-1.8.0-openjdk-devel java-25-openjdk-devel maven-openjdk25 tar gzip --nodocs --setopt=install_weak_deps=0 && dnf -y clean all
ENV JAVA_HOME /usr/lib/jvm/java-25-openjdk
ENV JAVA8_HOME /usr/lib/jvm/java-1.8.0-openjdk
RUN mvn --version

RUN mkdir /root/.gradle
COPY --from=artifacts /workspace/gradle/build.gradle /usr/local/etc/task.gradle
COPY --from=artifacts /workspace/gradle/build-v9.gradle /usr/local/etc/task-v9.gradle

COPY --from=artifacts /workspace/hack/maven.default.index /usr/local/etc/maven.default.index
COPY --from=artifacts /maven-index-data/central.archive-metadata.txt /usr/local/etc/maven-index.txt

COPY --from=artifacts /jdtls /jdtls/
COPY --from=artifacts /opt/java-analyzer-bundle.core.jar /jdtls/java-analyzer-bundle/java-analyzer-bundle.core/target/
COPY --from=artifacts /opt/fernflower.jar /bin/fernflower.jar
#COPY --from=artifacts /workspace/jdtls-bin-override/jdtls.py /jdtls/bin/jdtls.py
COPY --from=artifacts /workspace/LICENSE /licenses/

RUN ln -sf /root/.m2 /.m2 && chgrp -R 0 /root && chmod -R g=u /root

ENTRYPOINT ["/jdtls/bin/jdtls"]

LABEL \
        description="Migration Toolkit for Applications - JDTLS Server" \
        io.k8s.description="Migration Toolkit for Applications - JDTLS Server" \
        io.k8s.display-name="MTA - JDTLS Server" \
        io.openshift.maintainer.project="MTA" \
        io.openshift.tags="migration,modernization,mta,tackle,konveyor" \
        summary="Migration Toolkit for Applications - JDTLS Server"
