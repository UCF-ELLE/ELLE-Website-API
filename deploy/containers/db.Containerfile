# ELLE database: the official MySQL image, unchanged except for where the
# server program lives.
#
# Why: chdr runs its own MySQL, and AppArmor's profile for it attaches to any
# program at /usr/sbin/mysqld, including the one inside this container. That
# profile only allows the host's MySQL paths, so the container's server could
# not read /etc/my.cnf or its message files and started with the wrong
# settings. Under another name the profile doesn't attach; the container is
# still isolated by rootless Podman. The symlink keeps `mysqld` working for
# the image's entrypoint.
#
# Pinned on purpose; upgrade by hand (dump, change tag, rebuild, verify).
FROM docker.io/library/mysql:8.4.13
RUN mv /usr/sbin/mysqld /usr/sbin/mysqld-elle \
 && ln -s mysqld-elle /usr/sbin/mysqld
