#!/bin/bash

set -e

MAJORMINORVERSION="$(cat VERSION)"
VERSION="${VERSION_PREFIX}.0-local.$(date +%y%m%d%H%M%S)"

rm -rf LfsCompiler/bin/Debug/net8.0/*

dotnet build

dotnet pack LocalizeFromSource.nuspec --version "$VERSION" -o ../local-nuget
