# HELEP Helm Deployment

Student: TAMBI EMMANUEL TAMBI  
Matricule: ICTU20233726

Install Strimzi first, then apply the Kafka resources from `k8s/strimzi`.

```bash
kubectl create namespace helep
kubectl apply -n helep -f k8s/strimzi/kafka.yaml
kubectl apply -n helep -f k8s/strimzi/topics.yaml
helm dependency build ./helm/helep
helm upgrade --install helep ./helm/helep -n helep
```

Every service chart includes a Deployment, Service, Ingress, ConfigMap, Secret, HPA, PVC, and NetworkPolicy.
