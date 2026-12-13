#!/bin/bash
user=$1

userdel "$1"
groupdel "$1"
