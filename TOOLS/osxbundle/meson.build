osxbundle = custom_target('osxbundle',
    input: join_paths('mpv.app', 'Contents', 'Resources', 'icon.icns'),
    output: 'icon.icns.inc',
    command: [file2string, '@INPUT@', '@OUTPUT@', '@SOURCE_ROOT@'],
)
sources += osxbundle

# dark mode icon and Now Playing covers
foreach image: ['icon-dark.icns', 'cover-dark.png', 'cover-light.png']
    sources += custom_target(image + '.inc',
        input: image,
        output: image + '.inc',
        command: [file2string, '@INPUT@', '@OUTPUT@', '@SOURCE_ROOT@'],
    )
endforeach
