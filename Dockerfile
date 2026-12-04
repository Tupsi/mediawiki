#FROM php:8.3-fpm-alpine AS mw-base
FROM alpine AS builder

# SQLite Directory Setup
RUN set -eux; \
	mkdir -p /var/www/data; \
	chown -R www-data:www-data /var/www/data

# Version
ENV MEDIAWIKI_MAJOR_VERSION=1.43
ENV MEDIAWIKI_VERSION=1.43.13
ARG MEDIAWIKI_BRANCH=REL1_43

WORKDIR /var/www/html

# MediaWiki setup
RUN set -eux; \
	apk add --no-cache --virtual .fetch-deps \
		bzip2 \
		gnupg \
	; \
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
	rm -rf "$GNUPGHOME" mediawiki.tar.gz.sig mediawiki.tar.gz; \
	chown -R www-data:www-data extensions skins cache images; \
	apk del --no-network .fetch-deps

RUN mkdir -p /tmp/extensions /tmp/skins \
	&& apk update \
	&& apk add git \
	&& git clone -b ${MEDIAWIKI_BRANCH} --single-branch https://gerrit.wikimedia.org/r/mediawiki/extensions/Disambiguator /tmp/extensions/Disambiguator \
	&& git clone -b ${MEDIAWIKI_BRANCH} --single-branch https://gerrit.wikimedia.org/r/mediawiki/extensions/NoTitle /tmp/extensions/NoTitle \
	&& git clone https://github.com/StarCitizenTools/mediawiki-skins-Citizen.git /tmp/skins/Citizen

COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
USER root
RUN apk update && apk add --no-cache zip unzip git
WORKDIR /var/www/html
RUN cp -r /tmp/extensions/. /var/www/html/extensions/ \
 && cp -r /tmp/skins/Citizen /var/www/html/skins/Citizen/
COPY composer.json /var/www/html/composer.local.json
ENV COMPOSER_ALLOW_SUPERUSER=1
RUN composer update --no-dev --optimize-autoloader

# php with frankenphp
FROM dunglas/frankenphp:1.14-php8-alpine
RUN apk add --no-cache imagemagick && \
	install-php-extensions intl mysqli mbstring gd opcache
RUN chown -R www-data:www-data /data/caddy /config/caddy
WORKDIR /app/public
COPY ./web/Caddyfile /etc/caddy/Caddyfile
COPY ./web/Caddyfile /etc/frankenphp/Caddyfile
RUN frankenphp fmt --overwrite /etc/caddy/Caddyfile && \
	frankenphp fmt --overwrite /etc/frankenphp/Caddyfile
COPY --chown=www-data:www-data --from=builder /var/www/html/ /app/public/
USER www-data
