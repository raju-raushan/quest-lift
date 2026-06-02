import os
import glob
import re

app_data = os.getenv('APPDATA')
local_app_data = os.getenv('LOCALAPPDATA')

search_dirs = [
    os.path.join(app_data, 'Code', 'User', 'History'),
]

if local_app_data:
    for d in glob.glob(os.path.join(local_app_data, 'Google', 'AndroidStudio*')):
        search_dirs.append(os.path.join(d, 'LocalHistory'))

found_files = []
for sd in search_dirs:
    print(f"Searching in: {sd}")
    if os.path.exists(sd):
        for root, dirs, files in os.walk(sd):
            for file in files:
                try:
                    path = os.path.join(root, file)
                    with open(path, 'r', encoding='utf-8', errors='ignore') as f:
                        if 'class RegistrationScreen' in f.read():
                            found_files.append(path)
                except Exception as e:
                    pass

print("RESULTS:")
for f in found_files:
    print(f)
