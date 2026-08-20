# Third-party notices

LagMic's application distribution includes the following NuGet dependencies:

| Component | Version | License | Project |
|---|---:|---|---|
| NAudio.Core | 2.2.1 | MIT | https://github.com/naudio/NAudio |
| NAudio.Wasapi | 2.2.1 | MIT | https://github.com/naudio/NAudio |

Build and test packages such as xUnit and Microsoft.NET.Test.Sdk are development-only and are not copied into the desktop application package. Their package metadata and license files should be re-audited whenever versions change.

.NET runtime files in a self-contained package are licensed by Microsoft under the terms shipped with the .NET distribution. See https://dotnet.microsoft.com/en-us/dotnet_library_license.htm.

Virtual audio cable software is **not bundled** with LagMic. Users obtain it separately and accept its vendor's license. The LagMic MIT license does not apply to that software.

Before publishing a release, run:

```powershell
dotnet list LagMic.sln package --include-transitive
```

Compare the result with this inventory and include any new runtime package license notices.
