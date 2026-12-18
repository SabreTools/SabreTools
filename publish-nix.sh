#!/bin/bash

# This batch file assumes the following:
# - .NET 11.0 (or newer) SDK is installed and in PATH
# - zip is installed and in PATH (required for archiving)
# - Git is installed and in PATH (optional for latest commit)
#
# If any of these are not satisfied, the operation may fail
# in an unpredictable way and result in an incomplete output.

# Optional parameters
USE_ALL=false
INCLUDE_DEBUG=false
INCLUDE_RELEASE=false
NO_BUILD=false
NO_ARCHIVE=false
HAS_VERSION=false
BUILD_VERSION="NONE"
while getopts "udrbav:" OPTION; do
    case $OPTION in
    u)
        USE_ALL=true
        ;;
    d)
        INCLUDE_DEBUG=true
        ;;
    r)
        INCLUDE_RELEASE=true
        ;;
    b)
        NO_BUILD=true
        ;;
    a)
        NO_ARCHIVE=true
        ;;
    v)
        HAS_VERSION=true
        BUILD_VERSION=${OPTARG}
        ;;
    *)
        echo "Invalid option provided"
        exit 1
        ;;
    esac
done

# Ensure that the dotnet executable exists
if ! command -v dotnet >/dev/null 2>&1; then
    echo "The .NET 11 (or greater) SDK needs to be installed and in PATH"
    exit 127
fi

# Set the no archive flag if zip is not installed
if [ $NO_ARCHIVE = false ]; then
    if ! command -v zip >/dev/null 2>&1; then
        echo "zip not found, enabling no archive flag"
        NO_ARCHIVE=true
    fi
fi

# Set the current directory as a variable
BUILD_FOLDER=$PWD

# Set the current commit hash, if possible
if command -v git >/dev/null 2>&1; then
    COMMIT=$(git log --pretty=%H -1)
else
    COMMIT="dirty"
fi

# Output the selected options
echo "Selected Options:"
echo "  Use all frameworks (-u)               $USE_ALL"
echo "  Include debug builds (-d)             $INCLUDE_DEBUG"
echo "  Include release builds (-r)           $INCLUDE_RELEASE"
echo "  No build (-b)                         $NO_BUILD"
echo "  No archive (-a)                       $NO_ARCHIVE"
echo "  Version (-v)                          $HAS_VERSION ($BUILD_VERSION)"
echo " "

# Create the build matrix arrays
FRAMEWORKS=("net11.0")
RUNTIMES=("win-x86" "win-x64" "win-arm64" "linux-x64" "linux-arm64" "osx-x64" "osx-arm64")

# Use expanded lists, if requested
if [ $USE_ALL = true ]; then
    FRAMEWORKS=("net20" "net35" "net40" "net452" "net462" "net472" "net48" "netcoreapp3.1" "net5.0" "net6.0" "net7.0" "net8.0" "net9.0" "net10.0" "net11.0")
fi

# Create the filter arrays
VALID_APPLE_FRAMEWORKS=("net6.0" "net7.0" "net8.0" "net9.0" "net10.0" "net11.0")
VALID_CROSS_PLATFORM_FRAMEWORKS=("netcoreapp3.1" "net5.0" "net6.0" "net7.0" "net8.0" "net9.0" "net10.0" "net11.0")
VALID_CROSS_PLATFORM_RUNTIMES=("win-arm64" "linux-x64" "linux-arm64" "osx-x64" "osx-arm64")

# Only build if requested
if [ $NO_BUILD = false ]; then
    # Restore Nuget packages for all builds
    echo "Restoring Nuget packages"
    dotnet restore

    # Create Nuget Packages
    dotnet pack SabreTools.DatTools/SabreTools.DatTools.csproj --output $BUILD_FOLDER -c Debug
    dotnet pack SabreTools.FileTypes/SabreTools.FileTypes.csproj --output $BUILD_FOLDER -c Debug

    # Build SabreTools
    for FRAMEWORK in "${FRAMEWORKS[@]}"; do
        for RUNTIME in "${RUNTIMES[@]}"; do
            # Output the current build
            echo "===== Build SabreTools - $FRAMEWORK, $RUNTIME ====="

            # If we have an invalid combination of framework and runtime
            if [[ ! $(echo ${VALID_CROSS_PLATFORM_FRAMEWORKS[@]} | fgrep -w $FRAMEWORK) ]]; then
                if [[ $(echo ${VALID_CROSS_PLATFORM_RUNTIMES[@]} | fgrep -w $RUNTIME) ]]; then
                    echo "Skipped due to invalid combination"
                    continue
                fi
            fi

            # If we have Apple silicon but an unsupported framework
            if [[ ! $(echo ${VALID_APPLE_FRAMEWORKS[@]} | fgrep -w $FRAMEWORK) ]]; then
                if [ $RUNTIME = "osx-arm64" ]; then
                    echo "Skipped due to no Apple Silicon support"
                    continue
                fi
            fi

            # Only include Debug if set
            if [ $INCLUDE_DEBUG = true ]; then
                dotnet publish SabreTools/SabreTools.csproj -f $FRAMEWORK -r $RUNTIME -c Debug ---version-suffix $COMMIT
            fi

            # Only include Release if set
            if [ $INCLUDE_RELEASE = true ]; then
                dotnet publish SabreTools/SabreTools.csproj -f $FRAMEWORK -r $RUNTIME -c Release ---version-suffix $COMMIT
            fi
        done
    done
fi

# Only create archives if requested
if [ $NO_ARCHIVE = false ]; then
    # Only include a version if one exists
    if [ $HAS_VERSION = true ]; then
        VERSION_STRING="_$BUILD_VERSION"
    fi

    # Create SabreTools archives
    for FRAMEWORK in "${FRAMEWORKS[@]}"; do
        for RUNTIME in "${RUNTIMES[@]}"; do
            # Output the current build
            echo "===== Archive SabreTools - $FRAMEWORK, $RUNTIME ====="

            # If we have an invalid combination of framework and runtime
            if [[ ! $(echo ${VALID_CROSS_PLATFORM_FRAMEWORKS[@]} | fgrep -w $FRAMEWORK) ]]; then
                if [[ $(echo ${VALID_CROSS_PLATFORM_RUNTIMES[@]} | fgrep -w $RUNTIME) ]]; then
                    echo "Skipped due to invalid combination"
                    continue
                fi
            fi

            # If we have Apple silicon but an unsupported framework
            if [[ ! $(echo ${VALID_APPLE_FRAMEWORKS[@]} | fgrep -w $FRAMEWORK) ]]; then
                if [ $RUNTIME = "osx-arm64" ]; then
                    echo "Skipped due to no Apple Silicon support"
                    continue
                fi
            fi

            # Only include Debug if set
            if [ $INCLUDE_DEBUG = true ]; then
                cd $BUILD_FOLDER/SabreTools/bin/Debug/${FRAMEWORK}/${RUNTIME}/publish/
                zip -r $BUILD_FOLDER/SabreTools${VERSION_STRING}_${FRAMEWORK}_${RUNTIME}_debug.zip .
            fi

            # Only include Release if set
            if [ $INCLUDE_RELEASE = true ]; then
                cd $BUILD_FOLDER/SabreTools/bin/Release/${FRAMEWORK}/${RUNTIME}/publish/
                zip -r $BUILD_FOLDER/SabreTools${VERSION_STRING}_${FRAMEWORK}_${RUNTIME}_release.zip .
            fi
        done
    done

    # Reset the directory
    cd $BUILD_FOLDER
fi
