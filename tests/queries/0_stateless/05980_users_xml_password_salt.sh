#!/usr/bin/env bash

CUR_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../shell_config.sh
. "$CUR_DIR"/../shell_config.sh

DIR="${CLICKHOUSE_TMP}/${CLICKHOUSE_TEST_UNIQUE_NAME}"
mkdir -p "${DIR}"

# `display_secrets_in_show_and_select` makes `SHOW CREATE USERS` print the hash and the salt, which is
# the only place the salt is observable: `system.users` has no column for it.
echo '<clickhouse><users_config>users.xml</users_config><display_secrets_in_show_and_select>1</display_secrets_in_show_and_select></clickhouse>' > "${DIR}/config.xml"

# Loads the users read from stdin next to the `default` user and shows how each one authenticates.
function load_users()
{
    {
        echo '<clickhouse><profiles><default/></profiles><quotas><default/></quotas><users>'
        echo '<default><password></password><profile>default</profile><quota>default</quota><access_management>1</access_management></default>'
        cat
        echo '</users></clickhouse>'
    } > "${DIR}/users.xml"
    ${CLICKHOUSE_LOCAL} --config-file "${DIR}/config.xml" \
        --query "SHOW CREATE USERS SETTINGS format_display_secrets_in_show_and_select = 1" 2>&1 \
        | grep -v '^CREATE USER default '
}

# The hashes below are SHA256('qwerty7f3a9c1e5b2d4f60') and PBKDF2-HMAC-SHA256('qwerty', 'saltsaltsaltsalt', 4096),
# where 'saltsaltsaltsalt' is the base64-decoded salt.
echo "-- salted sha256 and scram, as a flat element and inside auth_methods"
load_users <<'EOF'
<u_sha256_flat>
    <password_sha256_hex salt="7f3a9c1e5b2d4f60">8dd49691b2dcf7ed95884dd54892b07de9eb1d95d68bf539456eb80c8d0782f7</password_sha256_hex>
</u_sha256_flat>
<u_sha256_methods>
    <auth_methods>
        <a1><password_sha256_hex salt="7f3a9c1e5b2d4f60">8dd49691b2dcf7ed95884dd54892b07de9eb1d95d68bf539456eb80c8d0782f7</password_sha256_hex></a1>
        <a2><password>plain_pass</password></a2>
    </auth_methods>
</u_sha256_methods>
<u_scram_flat>
    <password_scram_sha256_hex salt="c2FsdHNhbHRzYWx0c2FsdA==">73d89cb7f48170a2b0f043106498926963b181137368f6a95cb3e3caa9eafbfe</password_scram_sha256_hex>
</u_scram_flat>
<u_scram_methods>
    <auth_methods>
        <a1><password_scram_sha256_hex salt="c2FsdHNhbHRzYWx0c2FsdA==">73d89cb7f48170a2b0f043106498926963b181137368f6a95cb3e3caa9eafbfe</password_scram_sha256_hex></a1>
        <a2><password>plain_pass</password></a2>
    </auth_methods>
</u_scram_methods>
EOF

echo "-- an unsalted hash, and an empty salt, stay unsalted"
load_users <<'EOF'
<u_empty_salt><password_sha256_hex salt="">65e84be33532fb784c48129675f9eff3a682b27168c0ea744b2cf58ee02337c5</password_sha256_hex></u_empty_salt>
<u_unsalted><password_sha256_hex>65e84be33532fb784c48129675f9eff3a682b27168c0ea744b2cf58ee02337c5</password_sha256_hex></u_unsalted>
EOF

echo "-- salt on 'password' is rejected"
load_users <<'EOF' | grep -o -m1 "'password' does not accept a 'salt' attribute"
<u_salted_plaintext><password salt="7f3a9c1e5b2d4f60">qwerty</password></u_salted_plaintext>
EOF

echo "-- salt on 'password_bcrypt_hash' is rejected"
load_users <<'EOF' | grep -o -m1 "'password_bcrypt_hash' does not accept a 'salt' attribute"
<u_salted_bcrypt><password_bcrypt_hash salt="7f3a9c1e5b2d4f60">$2a$04$5nQvqncp7WGRfBG.nGaU/O59eNFFYuWXpp.sjFAhbwYgxSywzWa3i</password_bcrypt_hash></u_salted_bcrypt>
EOF

echo "-- salt inside auth_methods is rejected for the same elements"
load_users <<'EOF' | grep -o -m1 "'password_double_sha1_hex' does not accept a 'salt' attribute"
<u_salted_dsha1>
    <auth_methods>
        <a1><password_double_sha1_hex salt="7f3a9c1e5b2d4f60">eafbd9c4b3c8b40d509308e767b41671ee5bac68</password_double_sha1_hex></a1>
    </auth_methods>
</u_salted_dsha1>
EOF

rm -r "${DIR}"
