FROM php:7.4.33-fpm-bullseye

RUN set -eux; \
    printf '%s\n' \
        'deb [check-valid-until=no] https://snapshot.debian.org/archive/debian/20260831T235959Z bullseye main' \
        'deb [check-valid-until=no] https://snapshot.debian.org/archive/debian-security/20260831T235959Z bullseye-security main' \
        > /etc/apt/sources.list; \
    apt-get -o APT::Update::Error-Mode=any update; \
    apt-get install --yes --no-install-recommends \
        libfreetype6-dev \
        libicu-dev \
        libjpeg62-turbo-dev \
        libpng-dev \
        libzip-dev; \
    docker-php-ext-configure gd --with-freetype --with-jpeg; \
    docker-php-ext-install -j"$(nproc)" \
        gd \
        intl \
        mysqli \
        opcache \
        pdo_mysql \
        zip; \
    rm -rf /var/lib/apt/lists/*

COPY php.ini /usr/local/etc/php/conf.d/zz-joomla.ini

WORKDIR /var/www/html
EXPOSE 9000
