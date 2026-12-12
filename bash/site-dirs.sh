#!/bin/bash

echo "Creating directories"

$rootPath="/var/www";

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


folderName=$1;
$skipExisting=$2

echo "Checking input";

normName="${folderName//[^a-zA-Z0-9_]/}";

if [ -z $folderName ]; then
	echo "Special characters are replaced with empty string and dots with underscore\nSkip existing if set to 0 will exit with error if directory already exist";
    exit 1;
fi;

if [[ "$skipExisting" != "0" && "$skipExisting" != "1" ]]; then
      skipExisting="1";	
fi;

echo "Creating direcories"
appUser="${normName}_app";
siteUser="${normName}_site";
deployUser="${normName}_deploy";
 
users=("$appUser" "$siteUser" "$deployUser");


for user in "${users[@]}"; do
    create_user "$user" "$skipExisting";
done;

echo "Done users creattions"


