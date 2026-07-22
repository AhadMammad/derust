# derust Hive Metastore image — apache/hive 3.1.3 standalone metastore.
#
# Why 3.1.3 (not 4.x)? Iceberg's HiveCatalog, Spark's built-in Hive client, and Hudi's
# Hive-sync all use a Hive 2.3.x-era metastore thrift API (e.g. get_table). Hive 4.0's
# metastore removed those methods ("Invalid method name: 'get_table'"), so a 3.1.x
# metastore is the compatible choice for the whole lakehouse track.
#
# apache/hive:3.1.3 is linux/amd64 only, so on Apple Silicon it runs under emulation
# (works, just slower — the metastore takes longer to start).
#
# Adds: a modern PostgreSQL JDBC driver (the bundled 9.4 one can't do Postgres 16 SCRAM
# auth), the S3A connector on the classpath, and a core-site.xml pointing S3A at RustFS
# (the metastore mkdirs table locations on s3a://warehouse).
FROM --platform=linux/amd64 apache/hive:3.1.3

USER root
# S3A jars onto the metastore classpath (match the image's Hadoop 3.1.0).
RUN cp /opt/hadoop/share/hadoop/tools/lib/hadoop-aws-3.1.0.jar /opt/hive/lib/ && \
    cp /opt/hadoop/share/hadoop/tools/lib/aws-java-sdk-bundle-1.11.271.jar /opt/hive/lib/
# Replace the ancient bundled Postgres driver with a modern one (SCRAM-capable).
RUN rm -f /opt/hive/lib/postgresql-9.4*.jar
ADD https://repo1.maven.org/maven2/org/postgresql/postgresql/42.7.3/postgresql-42.7.3.jar \
    /opt/hive/lib/postgresql-42.7.3.jar
# S3A -> RustFS config, read from the canonical Hadoop config location.
COPY core-site.xml /opt/hadoop/etc/hadoop/core-site.xml
RUN chmod 644 /opt/hive/lib/postgresql-42.7.3.jar \
    /opt/hive/lib/hadoop-aws-3.1.0.jar \
    /opt/hive/lib/aws-java-sdk-bundle-1.11.271.jar \
    /opt/hadoop/etc/hadoop/core-site.xml
USER hive
