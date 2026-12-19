# Linewild is packaged from an already-built Flutter release bundle, so there
# is no useful debug subpackage to generate. RPM 4.20+ uses the boolean macro;
# older RPM releases use the debug_package template.
%global _enable_debug_packages 0
%global debug_package %{nil}

Name:           linewild
Version:        1.0.0
Release:        1%{?dist}
Summary:        Draw beyond the page: an endless canvas for sketches, notes and floor plans
BuildArch:      %{_target_cpu}
URL:            https://github.com/owuorbruce/Concepts-Clone
License:        AGPLv3
Source0:        %{name}-%{version}.tar.gz

Requires:       bash

%description
Linewild is an endless canvas for drawing, sketching and planning. Draw with pressure-sensitive pens and textured brushes, pick tools and colors from the tool wheel, and place objects and floor plans.

Your drawings stay on your device. Linewild has no account and no tracking, and it is free and open source under the AGPL-3.0, based on Butterfly by Linwood.

%prep
%setup -q

%install
rm -rf $RPM_BUILD_ROOT
mkdir -p $RPM_BUILD_ROOT/%{_bindir}
mkdir -p $RPM_BUILD_ROOT/%{_datadir}/%{name}
mkdir -p $RPM_BUILD_ROOT/%{_datadir}/pixmaps

# Copy binaries and architecture-specific files
cp %{name} $RPM_BUILD_ROOT/%{_datadir}/%{name}
cp -R lib $RPM_BUILD_ROOT/%{_datadir}/%{name}
cp -R data $RPM_BUILD_ROOT/%{_datadir}/%{name}

# Create symlink for the binary
ln -s %{_datadir}/%{name}/%{name} $RPM_BUILD_ROOT/%{_bindir}/%{name}

# Install the desktop file
desktop-file-install --dir=$RPM_BUILD_ROOT/usr/share/applications %{name}.desktop

%clean
rm -rf $RPM_BUILD_ROOT

%files
%{_bindir}/%{name}
%{_datadir}/%{name}
/usr/share/applications/

%changelog
