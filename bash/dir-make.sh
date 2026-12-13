#!/bin/bash

rootPath="/srv";

function create_directory () {

    path="${rootPath}/$1"
    exists=$( [ -d "$path" ] && echo "yes" || echo "no" )
     

    if [[ "$2" == "0" ]] && [[ $exists == "yes" ]] ; then
        echo "Directory $1 already exists. Exiting"
         return 1        
    fi
    echo $path
    mkdir -p "$path"   
}


echo "Checking input";

folderName=$1
skipExisting=$2

if [[ "$skipExisting" != "0" && "$skipExisting" != "1" ]]; then
      skipExisting="0";	
fi;

normName="${folderName//[^a-zA-Z0-9_]/}";

if [ -z $normName ]; then
	echo "Special characters are replaced with empty string and dots with underscore\nSkip existing if set to 0 will exit with error if directory already exist";
    exit 1;
fi;


echo "Creating directories"
webDirectory="${normName}/web"
create_directory $normName $skipExisting
create_directory $webDirectory $skipExisting

echo "Done directories creations"


