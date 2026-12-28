# Trust store paths signed with the `pupa` key, which `just deploy` signs every
# build with (~/.ssh/pupa-nix.key). Imported by every machine.
{
  nix.settings.trusted-public-keys = [
    "pupa:YGCsma0iqJ5pRWp85aHsY2Vz2np8B/SVWpVe8KdMNBs="
  ];
}
