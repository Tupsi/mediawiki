FROM php:8-fpm-alpine AS builder

# Version
ENV MEDIAWIKI_MAJOR_VERSION=1.43
ENV MEDIAWIKI_VERSION=1.43.14
ARG MEDIAWIKI_BRANCH=REL1_43

# MediaWiki setup
WORKDIR /var/www/html
RUN set -eux; \
        apk add --no-cache zip unzip git bzip2 gnupg curl; \
        curl -fSL "https://releases.wikimedia.org/mediawiki/${MEDIAWIKI_MAJOR_VERSION}/mediawiki-${MEDIAWIKI_VERSION}.tar.gz" -o mediawiki.tar.gz; \
        curl -fSL "https://releases.wikimedia.org/mediawiki/${MEDIAWIKI_MAJOR_VERSION}/mediawiki-${MEDIAWIKI_VERSION}.tar.gz.sig" -o mediawiki.tar.gz.sig; \
        export GNUPGHOME="$(mktemp -d)"; \
        gpg --batch --keyserver keyserver.ubuntu.com --recv-keys \
                D7D6767D135A514BEB86E9BA75682B08E8A3FEC4 \
                441276E9CCD15F44F6D97D18C119E1A64D70938E \
                F7F780D82EBFB8A56556E7EE82403E59F9F8CD79 \
                1D98867E82982C8FE0ABC25F9B69B3109D3BB7B0 \
                E059C034E7A430583C252F4AA8F734246D73B586 \
                7759DE19A22260232F251342FC4D45E75D14112B \
        ; \
        gpg --batch --verify mediawiki.tar.gz.sig mediawiki.tar.gz; \
        tar -x --strip-components=1 -f mediawiki.tar.gz; \
        gpgconf --kill all; \
        rm -rf "$GNUPGHOME" mediawiki.tar.gz.sig mediawiki.tar.gz;

RUN mkdir -p /tmp/extensions /tmp/skins \
        && git clone --depth 1 --branch ${MEDIAWIKI_BRANCH} --single-branch https://gerrit.wikimedia.org/r/mediawiki/extensions/Disambiguator /tmp/extensions/Disambiguator \
        && git clone --depth 1 --branch ${MEDIAWIKI_BRANCH} --single-branch https://gerrit.wikimedia.org/r/mediawiki/extensions/NoTitle /tmp/extensions/NoTitle \
        && git clone --depth 1 --branch v3.25.2 --single-branch https://github.com/StarCitizenTools/mediawiki-skins-Citizen.git /tmp/skins/Citizen

COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
COPY composer.json /var/www/html/composer.local.json
ENV COMPOSER_ALLOW_SUPERUSER=1
RUN cp -r /tmp/extensions/. /var/www/html/extensions/ \
        && cp -r /tmp/skins/Citizen /var/www/html/skins/Citizen/ \
        && composer update --no-dev --optimize-autoloader --ignore-platform-reqs

# php with frankenphp
FROM dunglas/frankenphp:1.14-php8-alpine
RUN apk add --no-cache imagemagick \
        && install-php-extensions intl mysqli mbstring gd opcache; \
        chown -R www-data:www-data /data/caddy /config/caddy
WORKDIR /app/public
COPY ./web/Caddyfile /etc/frankenphp/Caddyfile
RUN frankenphp fmt --overwrite /etc/frankenphp/Caddyfile
COPY --chown=www-data:www-data --from=builder /var/www/html/ /app/public/
USER www-data
LABEL org.opencontainers.image.description MediaWiki with extensions Disambiguator, NoTitle and Citizen Skin running with FrankenPHP
