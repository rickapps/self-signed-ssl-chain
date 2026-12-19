#!/bin/bash
# Edit the four lines below to suit 
country_code="US"
state_province="Colorado"
city_town="Denver"
dept_name="SSL\/TLS"

read -p "Name of your company? " company_name
read -p "Domain name for your intranet? " domain_name
while true; do
read -p "Wildcard? Include all subdomains for this domain? (y/n) " yn
case $yn in
    [yY] ) isWildCard=true
    break;;
    [nN] ) isWildCard=false
    break;;
    * ) echo Answer y or n
esac
done
while true; do
# -s hides the password as it is typed
read -s -p "Enter the password you want to use for private key files: " password
echo
# verify the password
read -s -p "Enter the password again: " password2
echo
if [ "$password" == "$password2" ]; then
break
else
echo "Passwords do not match. Try again."
fi
done
# Pass the password to openssl through an environment variable (env:KEY_PASSWORD) rather than
# on the command line (pass:...), where other users could see it in the process list.
export KEY_PASSWORD="$password"

root_CN_name=${company_name}" Root CA"
intermediate_CN_name=${company_name}" Intermediate CA"
# Browsers ignore the CN and only accept the hostnames listed in subjectAltName (SAN),
# so every enduser cert needs a SAN. A wildcard does not cover the bare domain, so list both.
if [ "$isWildCard" = true ]
then
echo subjectAltName=DNS:${domain_name},DNS:*.${domain_name} | cat enduser.ext - > enduserTmp.ext
domain_name="*."${domain_name}
else
echo subjectAltName=DNS:${domain_name} | cat enduser.ext - > enduserTmp.ext
fi
# Create our three private/public key pairs; root, intermediate, enduser
# All three files will be encrypted with the same password.
openssl genrsa -aes256 -passout env:KEY_PASSWORD -out rootCA_key.pem 4096
openssl genrsa -aes256 -passout env:KEY_PASSWORD -out intermediate_key.pem 4096
openssl genrsa -aes256 -passout env:KEY_PASSWORD -out enduser_key.pem 4096

# Create three certificate signing requests.
openssl req -new -key rootCA_key.pem -passin env:KEY_PASSWORD -out rootCA.csr -subj "/C=$country_code/ST=$state_province/L=$city_town/O=$company_name/OU=$dept_name/CN=$root_CN_name"
openssl req -new -key intermediate_key.pem -passin env:KEY_PASSWORD -out intermediate.csr -subj "/C=$country_code/ST=$state_province/L=$city_town/O=$company_name/OU=$dept_name/CN=$intermediate_CN_name"
openssl req -new -key enduser_key.pem -passin env:KEY_PASSWORD -out enduser.csr -subj "/C=$country_code/ST=$state_province/L=$city_town/O=$company_name/OU=$dept_name/CN=$domain_name"

# Create the root certificate. It is signed using the same private key used to create the request.
# Note that this alone does not make it a valid root. It also must contain certain X.509 extensions
# such as CA:TRUE
openssl x509 -req -in rootCA.csr -key rootCA_key.pem -passin env:KEY_PASSWORD -days 1825 -out rootCA.crt -extfile rootCA.ext
# Create the intermediate certificate. X.509 extension CA:TRUE must also be applied to this certificate so it can sign others.
openssl x509 -CA rootCA.crt -CAkey rootCA_key.pem -passin env:KEY_PASSWORD -days 1825 -req -in intermediate.csr -out intermediate.crt -extfile intermediate.ext
# Create the enduser cert signed by the intermediate cert.
openssl x509 -CA intermediate.crt -CAkey intermediate_key.pem -passin env:KEY_PASSWORD -days 730 -req -in enduser.csr -out enduser.crt -extfile enduserTmp.ext
# Remove the temporary file.
rm enduserTmp.ext

# openssl x509 already writes certificates in PEM format, so the .pem files below are
# plain copies of the .crt files, under the names some programs expect.
# Root: add to the trusted store on every client.
# Fedora: copy to /etc/pki/ca-trust/source/anchors, then run update-ca-trust
# Ubuntu: copy rootCA.crt (must end in .crt) to /usr/local/share/ca-certificates, then run update-ca-certificates
cp rootCA.crt rootCA.pem
# Intermediate and enduser: add to your webserver.
# You will also need to add enduser_key.pem to your webserver store. You may need to
# remove the password protection prior to uploading:
#   openssl pkey -in enduser_key.pem -out enduser_key_nopass.pem
cp intermediate.crt intermediate_cert.pem
cp enduser.crt enduser_cert.pem