#!/usr/bin/env python3
"""Generate WDAStandalone.xcodeproj/project.pbxproj for the standalone WDA app.

A minimal iOS application target that compiles:
  main.m, WDAAppDelegate.m, WDAStatusViewController.m
and links:
  WebDriverAgentLib.framework (built separately from wda/WebDriverAgent.xcodeproj),
  XCTest.framework, UIKit.framework, Foundation.framework.

Frameworks are NOT embedded by this project — codemagic.yaml copies
WebDriverAgentLib.framework + XCTest.framework + libXCTestSwiftSupport.dylib
+ Testing.framework into the .app's Frameworks/ after the build, so dyld
finds them via @executable_path/Frameworks. This keeps the project small
and avoids Embed-Frameworks pbxproj complexity.

Run: python3 generate_project.py
Output: WDAStandalone.xcodeproj/project.pbxproj
"""
import hashlib
import os

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "WDAStandalone.xcodeproj")
OUT_PATH = os.path.join(OUT_DIR, "project.pbxproj")


def uid(name):
    """Deterministic 24-char hex UUID from a name."""
    return hashlib.sha1(name.encode("utf-8")).hexdigest()[:24].upper()


SOURCES = ["main.m", "WDAAppDelegate.m", "WDAStatusViewController.m"]
HEADERS = ["WDAAppDelegate.h", "WDAStatusViewController.h"]
# (name, path, sourceTree)
FRAMEWORKS = [
    ("UIKit.framework", "System/Library/Frameworks/UIKit.framework", "SDKROOT"),
    ("Foundation.framework", "System/Library/Frameworks/Foundation.framework", "SDKROOT"),
    ("XCTest.framework", "Platforms/iPhoneOS.platform/Developer/Library/Frameworks/XCTest.framework", "DEVELOPER_DIR"),
    ("WebDriverAgentLib.framework", "../build/Frameworks/WebDriverAgentLib.framework", "SOURCE_ROOT"),
]

I = {}
for key in [
    "Project", "Target",
    "SourcesPhase", "FrameworksPhase", "ResourcesPhase",
    "ConfigListProject", "ConfigListTarget",
    "ConfigProjectDebug", "ConfigProjectRelease",
    "ConfigTargetDebug", "ConfigTargetRelease",
    "GroupMain", "GroupProducts", "GroupApp", "GroupFrameworks",
    "FileRefApp",
]:
    I[key] = uid("WDAStandalone:" + key)
for n in SOURCES + HEADERS:
    I["ref:" + n] = uid("WDAStandalone:ref:" + n)
    I["bf:" + n] = uid("WDAStandalone:bf:" + n)
for n, _, _ in FRAMEWORKS:
    I["ref:" + n] = uid("WDAStandalone:ref:" + n)
    I["bf:" + n] = uid("WDAStandalone:bf:" + n)
I["ref:Info.plist"] = uid("WDAStandalone:ref:Info.plist")


def build_files():
    out = []
    for n in SOURCES:
        out.append(f'\t\t{I["bf:" + n]} /* {n} in Sources */ = {{isa = PBXBuildFile; fileRef = {I["ref:" + n]} /* {n} */; }};')
    for n, _, _ in FRAMEWORKS:
        out.append(f'\t\t{I["bf:" + n]} /* {n} in Frameworks */ = {{isa = PBXBuildFile; fileRef = {I["ref:" + n]} /* {n} */; }};')
    return "\n".join(out)


def file_refs():
    out = []
    out.append(f'\t\t{I["FileRefApp"]} /* WDAStandalone.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = WDAStandalone.app; sourceTree = BUILT_PRODUCTS_DIR; }};')
    for n in SOURCES:
        out.append(f'\t\t{I["ref:" + n]} /* {n} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.c.objc; path = {n}; sourceTree = "<group>"; }};')
    for n in HEADERS:
        out.append(f'\t\t{I["ref:" + n]} /* {n} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.c.h; path = {n}; sourceTree = "<group>"; }};')
    out.append(f'\t\t{I["ref:Info.plist"]} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; }};')
    for n, p, tree in FRAMEWORKS:
        out.append(f'\t\t{I["ref:" + n]} /* {n} */ = {{isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = {n}; path = {p}; sourceTree = {tree}; }};')
    return "\n".join(out)


def groups():
    app_children = ",\n".join(f'\t\t\t\t{I["ref:" + n]} /* {n} */' for n in SOURCES + HEADERS)
    app_children += f',\n\t\t\t\t{I["ref:Info.plist"]} /* Info.plist */'
    fw_children = ",\n".join(f'\t\t\t\t{I["ref:" + n]} /* {n} */' for n, _, _ in FRAMEWORKS)
    return f"""\t\t{I["GroupMain"]} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{I["GroupApp"]} /* WDAStandalone */,
\t\t\t\t{I["GroupFrameworks"]} /* Frameworks */,
\t\t\t\t{I["GroupProducts"]} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{I["GroupProducts"]} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{I["FileRefApp"]} /* WDAStandalone.app */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{I["GroupApp"]} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{app_children},
\t\t\t);
\t\t\tpath = WDAStandalone;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{I["GroupFrameworks"]} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{fw_children},
\t\t\t);
\t\t\tname = Frameworks;
\t\t\tsourceTree = "<group>";
\t\t}};"""


def phases():
    src = ",\n".join(f'\t\t\t\t{I["bf:" + n]} /* {n} in Sources */' for n in SOURCES)
    fw = ",\n".join(f'\t\t\t\t{I["bf:" + n]} /* {n} in Frameworks */' for n, _, _ in FRAMEWORKS)
    return f"""/* Begin PBXFrameworksBuildPhase section */
\t\t{I["FrameworksPhase"]} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{fw},
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXResourcesBuildPhase section */
\t\t{I["ResourcesPhase"]} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{I["SourcesPhase"]} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{src},
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */"""


TARGET_SETTINGS = """\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tFRAMEWORK_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"$(SRCROOT)/../build/Frameworks",
\t\t\t\t);
\t\t\t\tINFOPLIST_FILE = WDAStandalone/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 13.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.facebook.WebDriverAgent;
\t\t\t\tPRODUCT_NAME = WebDriverAgent;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";"""


def configs():
    return f"""\t\t{I["ConfigProjectDebug"]} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCODE_SIGN_IDENTITY = "";
\t\t\t\tCODE_SIGNING_ALLOWED = NO;
\t\t\t\tCODE_SIGNING_REQUIRED = NO;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (
\t\t\t\t\t"DEBUG=1",
\t\t\t\t\t"$(inherited)",
\t\t\t\t);
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 13.0;
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{I["ConfigProjectRelease"]} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCODE_SIGN_IDENTITY = "";
\t\t\t\tCODE_SIGNING_ALLOWED = NO;
\t\t\t\tCODE_SIGNING_REQUIRED = NO;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tENABLE_NS_ASSERTIONS = NO;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 13.0;
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tVALIDATE_PRODUCT = YES;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{I["ConfigTargetDebug"]} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{TARGET_SETTINGS}
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{I["ConfigTargetRelease"]} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{TARGET_SETTINGS}
\t\t\t}};
\t\t\tname = Release;
\t\t}};"""


def build_pbxproj():
    return f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{build_files()}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{file_refs()}
/* End PBXFileReference section */

{phases()}

/* Begin PBXGroup section */
{groups()}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{I["Target"]} /* WDAStandalone */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {I["ConfigListTarget"]} /* Build configuration list for PBXNativeTarget "WDAStandalone" */;
\t\t\tbuildPhases = (
\t\t\t\t{I["SourcesPhase"]} /* Sources */,
\t\t\t\t{I["FrameworksPhase"]} /* Frameworks */,
\t\t\t\t{I["ResourcesPhase"]} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = WDAStandalone;
\t\t\tproductName = WDAStandalone;
\t\t\tproductReference = {I["FileRefApp"]} /* WDAStandalone.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{I["Project"]} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{I["Target"]} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.4;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {I["ConfigListProject"]} /* Build configuration list for PBXProject "WDAStandalone" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {I["GroupMain"]};
\t\t\tproductRefGroup = {I["GroupProducts"]} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{I["Target"]} /* WDAStandalone */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin XCBuildConfiguration section */
{configs()}
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{I["ConfigListProject"]} /* Build configuration list for PBXProject "WDAStandalone" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{I["ConfigProjectDebug"]} /* Debug */,
\t\t\t\t{I["ConfigProjectRelease"]} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{I["ConfigListTarget"]} /* Build configuration list for PBXNativeTarget "WDAStandalone" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{I["ConfigTargetDebug"]} /* Debug */,
\t\t\t\t{I["ConfigTargetRelease"]} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */

\t}};
\trootObject = {I["Project"]} /* Project object */;
}}
"""


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    content = build_pbxproj()
    with open(OUT_PATH, "w") as f:
        f.write(content)
    print("wrote", OUT_PATH)


if __name__ == "__main__":
    main()
