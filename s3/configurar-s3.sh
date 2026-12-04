#!/bin/bash
# Configuración del bucket S3-KS (equivalente AWS CLI de lo aplicado vía API).
# Se hace fuera de Terraform porque el rol del Learner Lab deniega s3:GetObjectLockConfiguration.
B=s3-ks-acada1
aws s3api create-bucket --bucket $B --region us-east-1
aws s3api put-bucket-tagging --bucket $B --tagging 'TagSet=[{Key=Name,Value=S3-KS},{Key=Proyecto,Value=EFT-CCY0010}]'
aws s3api put-public-access-block --bucket $B --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=false,RestrictPublicBuckets=false
aws s3api put-bucket-versioning --bucket $B --versioning-configuration Status=Enabled
aws s3api put-bucket-policy --bucket $B --policy '{
  "Version":"2012-10-17",
  "Statement":[{"Sid":"LecturaPublicaRecursosEstaticos","Effect":"Allow","Principal":"*",
                "Action":"s3:GetObject","Resource":"arn:aws:s3:::'$B'/*"}]}'
aws s3 cp logo-ks.png   s3://$B/ --content-type image/png
aws s3 cp banner-ks.png s3://$B/ --content-type image/png
aws s3 cp estilos.css   s3://$B/ --content-type text/css
