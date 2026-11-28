#!/bin/bash

set -e

MAJORMINOR="$(cat VERSION)"
VERSION="${MAJORMINOR}.0-local.$(date +%y%m%d%H%M%S)"

rm -rf LfsCompiler/bin/Debug/net8.0/*

dotnet build -c Release

dotnet pack LocalizeFromSource.nuspec --version "$VERSION" -o ../local-nuget
