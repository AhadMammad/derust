# derust lakehouse Spark image — Spark 3.5.3 + JupyterLab (from the base) plus:
#   - the S3A connector (hadoop-aws + AWS SDK) so Spark reads/writes RustFS over s3a://
#   - the PostgreSQL JDBC driver (to peek into the Hive Metastore DB in lab 12)
#   - Iceberg / Delta / Hudi jars kept in SEPARATE /opt/jars/<format>/ dirs (NOT on the
#     default classpath) so each lab adds only its format via --jars and formats never
#     collide on the classpath.
#
# Base is Spark 3.5.3 / Hadoop 3.3.4 / Scala 2.12.18 / Java 17 (verified from the image),
# so every jar below is pinned to match.
FROM quay.io/jupyter/pyspark-notebook:spark-3.5.3

USER root

ARG MAVEN=https://repo1.maven.org/maven2

# Versions pinned to the base image's Spark 3.5.3 / Hadoop 3.3.4 / Scala 2.12.
ARG HADOOP_AWS=3.3.4
ARG AWS_SDK=1.12.262
ARG PG_JDBC=42.7.3
ARG ICEBERG=1.6.1
ARG DELTA=3.2.1
ARG HUDI=1.0.2

# 1) Universal jars -> onto the Spark classpath (needed by every lab).
RUN set -eux; \
    cd "${SPARK_HOME}/jars"; \
    curl -fsSLO ${MAVEN}/org/apache/hadoop/hadoop-aws/${HADOOP_AWS}/hadoop-aws-${HADOOP_AWS}.jar; \
    curl -fsSLO ${MAVEN}/com/amazonaws/aws-java-sdk-bundle/${AWS_SDK}/aws-java-sdk-bundle-${AWS_SDK}.jar; \
    curl -fsSLO ${MAVEN}/org/postgresql/postgresql/${PG_JDBC}/postgresql-${PG_JDBC}.jar

# 2) Format jars -> isolated dirs; each lab picks its own via --jars.
RUN set -eux; \
    mkdir -p /opt/jars/iceberg /opt/jars/delta /opt/jars/hudi; \
    curl -fsSL -o /opt/jars/iceberg/iceberg-spark-runtime-3.5_2.12-${ICEBERG}.jar \
        ${MAVEN}/org/apache/iceberg/iceberg-spark-runtime-3.5_2.12/${ICEBERG}/iceberg-spark-runtime-3.5_2.12-${ICEBERG}.jar; \
    curl -fsSL -o /opt/jars/iceberg/iceberg-aws-bundle-${ICEBERG}.jar \
        ${MAVEN}/org/apache/iceberg/iceberg-aws-bundle/${ICEBERG}/iceberg-aws-bundle-${ICEBERG}.jar; \
    curl -fsSL -o /opt/jars/delta/delta-spark_2.12-${DELTA}.jar \
        ${MAVEN}/io/delta/delta-spark_2.12/${DELTA}/delta-spark_2.12-${DELTA}.jar; \
    curl -fsSL -o /opt/jars/delta/delta-storage-${DELTA}.jar \
        ${MAVEN}/io/delta/delta-storage/${DELTA}/delta-storage-${DELTA}.jar; \
    curl -fsSL -o /opt/jars/hudi/hudi-spark3.5-bundle_2.12-${HUDI}.jar \
        ${MAVEN}/org/apache/hudi/hudi-spark3.5-bundle_2.12/${HUDI}/hudi-spark3.5-bundle_2.12-${HUDI}.jar; \
    chmod -R a+r /opt/jars

# 3) Baked Spark defaults (S3A -> RustFS, Hive Metastore catalog, warehouse on RustFS).
COPY spark-defaults.conf ${SPARK_HOME}/conf/spark-defaults.conf

# Convenience env the labs read (jar globs per format).
ENV ICEBERG_JARS=/opt/jars/iceberg/* \
    DELTA_JARS=/opt/jars/delta/* \
    HUDI_JARS=/opt/jars/hudi/*

USER ${NB_UID}
