#!/bin/bash


function create_user() {
    if [[ "$2" == "0" ]] && user_exists "$1" ; then
        echo "User $1 already exists. Skipping user creation";
        return;        
    fi
    useradd --system --user-group --shell /usr/sbin/nologin --no-create-home "$1";
}

function user_exists() {
    id -u "$1" &>/dev/null;
       
}

echo "Creating users"
echo "Checking input";

userName=$1;
$skipExisting=$2


normName="${userName//[^a-zA-Z0-9_]/}";

if [ -z $userName ]; then
	echo "Usage: make-user username [onlynew]\nSpecial characters are replaced with empty string and dots with underscore\nnolynew:1. If user exists, script will exit with error.Defaults to 0";
    exit 1;
fi;

if [[ "$skipExisting" != "0" && "$skipExisting" != "1" ]]; then
      skipExisting="1";	
fi;

echo "Creatng users"
appUser="${normName}_app";
siteUser="${normName}_site";
deployUser="${normName}_deploy";
 
users=("$appUser" "$siteUser" "$deployUser");


for user in "${users[@]}"; do
    create_user "$user" "$skipExisting";
done;

echo "Done users creattions"


