mkdir -p test1/test2
useradd testU1 -M
useradd testU2 -M


echo "Testing recursive"
../dir-permissions.sh test1 testU1 testU2 755 1

ls -l 
ls -l test1

echo "Testing no recursive"
../dir-permissions.sh test1 testU1 testU1 700 0

ls -l
ls -l test1

userdel testU1
userdel testU2
rm -rf test1
