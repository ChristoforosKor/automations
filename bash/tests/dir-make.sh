echo "Testing dirs"

root="/srv"
dir="test"

../dir-make.sh $dir

echo "Checking creation"
echo "ls -l $root"
ls -l "${root}"
echo "ls -l ${root}/${dir}"
ls -l "${root}/${dir}"


echo "Checking error on no skipping existins"

../dir-make.sh $dir  0


rm -rf "${root}/${dir}"

