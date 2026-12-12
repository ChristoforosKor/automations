#!/bin/bash

#Prepare variables
domain=$1
skipExistingUser=$2

sitePath="/var/www";


if [ -z $domain ]; then
    echo "Usage makesite.sh sitename"
    exit 1
fi

noTLD="${domain%.*}"

./user-make.sh $noTLD $skipExistingUser




