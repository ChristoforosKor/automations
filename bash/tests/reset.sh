#!/bin/bash

userdel test_app
userdel test_deploy
userdel test_process

rm -rf /srv/test
rmdir /srv/test
