#!/bin/bash

folderName=$1
owner=$2
group=$3
recursive=$4

if [ "$#" -lt 4 ]; then
    echo "Usage: $0 directory owner group recursive"
    exit 1
fi


if [[ "$recursive" != "1" ]] && [["$recursive" != "2"]]; then
    recursive="1";
fi
echo $recursive

normName="${folderName//[^a-zA-Z0-9_]/}";
if [ -z $normName ]; then
	echo "Special characters are replaced with empty string and dots with underscore\nSkip existing if set to 0 will exit with error if directory already exist";
    exit 1;
fi;

echo "Applying ownership"


if [ "$recursive" == "1" ]; then
    flag="-R"
else
    flag=""
fi


chown $flag "${owner}:${group}" "$normName"
"

echo "Done applying ownership"
